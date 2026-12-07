// SpreadPaper/Services/LiveWallpaperController.swift

import AppKit
import AVFoundation

/// One video and where the editor placed it on the spread.
struct LiveWallpaperSource {
    let videoURL: URL
    /// Pixel size of the frame the placement was made against, which is the poster's.
    let size: CGSize
    /// Editor drag offset, in preview points.
    let offset: CGSize
    let scale: CGFloat
    let previewScale: CGFloat
    let isFlipped: Bool
}

/// The still a video wallpaper is placed by in the editor and falls back to on the desktop.
enum VideoPoster {
    /// First frame of the video at `url`, upright and at full size.
    /// Nil when the file holds no video that can be read.
    nonisolated static func firstFrame(of url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        return try? await generator.image(at: .zero).image
    }
}

/// Plays one looping video behind the desktop icons of every display, each display showing
/// its own part of it. macOS has no video desktop, so the app draws one: a borderless window
/// per display at desktop level, all fed by a single player so the displays never drift apart.
/// Playback lasts as long as the app does; the still wallpaper underneath is the fallback.
final class LiveWallpaperController {
    /// The connected displays and the canvas they span, read fresh on every rebuild.
    private let layout: () -> (screens: [DisplayInfo], canvas: CGRect)
    private var source: LiveWallpaperSource?
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var windows: [NSWindow] = []
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var screensAsleep = false
    private var sessionInactive = false
    private var screenLocked = false
    /// False until the system has reported on one of these windows. Until then they count as
    /// visible, so a system that never reports on a desktop-level window still gets its video.
    private var occlusionReported = false

    /// True while a video wallpaper is on the desktop.
    var isRunning: Bool { source != nil }

    init(layout: @escaping () -> (screens: [DisplayInfo], canvas: CGRect)) {
        self.layout = layout
    }

    /// Replaces whatever is playing with `source`, looped and silent.
    func start(_ source: LiveWallpaperSource) {
        stop()
        self.source = source
        let player = AVQueuePlayer()
        player.isMuted = true
        player.allowsExternalPlayback = false
        // A wallpaper must not keep the displays awake the way a film does.
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: source.videoURL))
        self.player = player
        buildWindows()
        observe()
        updatePlayback()
    }

    /// Takes the video off the desktop, leaving the still wallpaper that sits under it.
    func stop() {
        for observer in observers { observer.center.removeObserver(observer.token) }
        observers = []
        closeWindows()
        player?.pause()
        looper = nil
        player = nil
        source = nil
        screensAsleep = false
        sessionInactive = false
        screenLocked = false
    }

    // MARK: - Windows

    /// One window per display, each clipping the shared video to that display's part of the canvas.
    private func buildWindows() {
        closeWindows()
        occlusionReported = false
        guard let source, let player else { return }
        let (screens, canvas) = layout()
        for display in screens {
            let frame = display.screen.frame
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isExcludedFromWindowsMenu = true
            window.canHide = false
            window.hasShadow = false
            window.animationBehavior = .none
            // Clear, so the still wallpaper underneath shows until the first frame arrives,
            // and stays in view if the video cannot be played at all.
            window.isOpaque = false
            window.backgroundColor = .clear

            let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
            view.wantsLayer = true
            view.layer?.masksToBounds = true
            let layer = AVPlayerLayer(player: player)
            // The frame already has the video's proportions; `.resize` keeps it exact.
            layer.videoGravity = .resize
            let spec = RenderSpec(
                screenFrame: display.frame,
                totalCanvas: canvas,
                offset: source.offset,
                imageScale: source.scale,
                previewScale: source.previewScale,
                isFlipped: source.isFlipped,
                deviceScale: 1,
                colorSpace: nil
            )
            layer.frame = WallpaperRenderer.drawRect(sourceSize: source.size, spec: spec, deviceScale: 1)
            if source.isFlipped {
                layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
            }
            view.layer?.addSublayer(layer)
            window.contentView = view
            window.setFrame(frame, display: true)
            // The app is often in the background when this runs, at login for one.
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    private func closeWindows() {
        for window in windows { window.close() }
        windows = []
    }

    // MARK: - Pausing

    /// Follows display changes and the events that hide the desktop.
    /// Runs on its own observers: the main window's tasks stop when that window closes,
    /// which is the usual state while a video wallpaper plays.
    private func observe() {
        let workspace = NSWorkspace.shared.notificationCenter
        on(NSApplication.didChangeScreenParametersNotification, in: .default) { [weak self] _ in
            self?.buildWindows()
            self?.updatePlayback()
        }
        on(NSWorkspace.screensDidSleepNotification, in: workspace) { [weak self] _ in
            self?.screensAsleep = true
            self?.updatePlayback()
        }
        on(NSWorkspace.screensDidWakeNotification, in: workspace) { [weak self] _ in
            self?.screensAsleep = false
            self?.updatePlayback()
        }
        on(NSWorkspace.sessionDidResignActiveNotification, in: workspace) { [weak self] _ in
            self?.sessionInactive = true
            self?.updatePlayback()
        }
        on(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) { [weak self] _ in
            self?.sessionInactive = false
            self?.updatePlayback()
        }
        // The lock screen sends no public notification. These two names are the long-standing
        // ones; if they ever stop arriving the video simply keeps playing behind the lock screen.
        let distributed = DistributedNotificationCenter.default()
        on(Notification.Name("com.apple.screenIsLocked"), in: distributed) { [weak self] _ in
            self?.screenLocked = true
            self?.updatePlayback()
        }
        on(Notification.Name("com.apple.screenIsUnlocked"), in: distributed) { [weak self] _ in
            self?.screenLocked = false
            self?.updatePlayback()
        }
        on(NSWindow.didChangeOcclusionStateNotification, in: .default) { [weak self] sender in
            guard let self, windows.contains(where: { ObjectIdentifier($0) == sender }) else { return }
            occlusionReported = true
            updatePlayback()
        }
    }

    /// Registers `action` for a notification, delivered on the main queue with the sender's identity.
    private func on(
        _ name: Notification.Name,
        in center: NotificationCenter,
        _ action: @escaping @MainActor (ObjectIdentifier?) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
            let sender = (note.object as AnyObject?).map(ObjectIdentifier.init)
            MainActor.assumeIsolated { action(sender) }
        }
        observers.append((center, token))
    }

    /// Plays only while someone can see it: displays awake, this user's session in front
    /// and unlocked, and at least one display's wallpaper not fully covered.
    private func updatePlayback() {
        guard let player else { return }
        let visible = !occlusionReported || windows.contains { $0.occlusionState.contains(.visible) }
        if Self.shouldPlay(screensAsleep: screensAsleep, sessionInactive: sessionInactive || screenLocked, anyWindowVisible: visible) {
            player.play()
        } else {
            player.pause()
        }
    }

    /// The pause rule on its own, so it can be read and tested without a window.
    nonisolated static func shouldPlay(screensAsleep: Bool, sessionInactive: Bool, anyWindowVisible: Bool) -> Bool {
        !screensAsleep && !sessionInactive && anyWindowVisible
    }
}
