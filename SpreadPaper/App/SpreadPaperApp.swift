// SpreadPaper/App/SpreadPaperApp.swift

import CoreServices
import SwiftUI

/// Entry point: one main window routed by AppNavigation, a Settings scene, and the startup tasks.
@main
struct SpreadPaperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var manager: WallpaperManager
    @State private var navigation = AppNavigation()
    @State private var settings = AppSettings.shared
    @State private var updateChecker = UpdateChecker.shared
    @State private var hasCheckedForUpdates = false

    /// Forces the dark appearance on every window, Settings included, and puts a video
    /// wallpaper back once the app has finished launching. It cannot wait for the main window,
    /// since at login there is none, and it must not come sooner: wallpaper windows that are up
    /// before launch ends make macOS skip opening the main window.
    init() {
        NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        let manager = WallpaperManager()
        _manager = State(initialValue: manager)
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
        ) { _ in
            // One turn later, so the windows the launch itself opens are in place first.
            DispatchQueue.main.async { manager.resumeLiveWallpaper() }
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                mainContent

                if navigation.showCreationModal {
                    CreationModal(navigation: navigation, manager: manager)
                }
            }
            .ignoresSafeArea()
            .frame(minWidth: 900, minHeight: 600)
            .background(Color.cdBgPrimary)
            .followsClockSettings()
            .task {
                await manager.listenForScreenChanges()
            }
            .task {
                await checkForUpdates()
            }
            .onAppear {
                if !settings.hasCompletedWizard {
                    navigation.route = .wizard
                }
            }
        }
        .windowStyle(.hiddenTitleBar)

        Settings {
            SettingsView(manager: manager)
        }
    }

    @ViewBuilder
    private var mainContent: some View {
        switch navigation.route {
        case .wizard:
            WizardView(navigation: navigation)
        case .gallery:
            GalleryView(manager: manager, navigation: navigation)
        case .editor(let presetId):
            if let preset = manager.presets.first(where: { $0.id == presetId }) {
                EditorView(manager: manager, navigation: navigation, wallpaperType: preset.kind, presetId: presetId)
            } else {
                GalleryView(manager: manager, navigation: navigation)
            }
        case .editorNew(let type):
            EditorView(manager: manager, navigation: navigation, wallpaperType: type, presetId: nil)
        }
    }

    /// Runs the update check once per launch, after a short delay so startup stays snappy.
    private func checkForUpdates() async {
        guard !hasCheckedForUpdates else { return }
        hasCheckedForUpdates = true
        try? await Task.sleep(for: .seconds(2))
        await updateChecker.checkForUpdates()
    }
}

/// Launch behaviour SwiftUI has no scene for. It exists for the video wallpaper,
/// which keeps the app running with no main window on screen.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// At login the system opened the app to put the wallpaper back, not the user,
    /// so the gallery stays off the screen until it is asked for.
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard Self.launchedAtLogin(NSAppleEventManager.shared().currentAppleEvent) else { return }
        DispatchQueue.main.async {
            for window in NSApp.windows where window.canBecomeMain { window.close() }
        }
    }

    /// True when the launch event says the system started the app as a login item.
    static func launchedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
