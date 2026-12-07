// SpreadPaper/Views/WizardView.swift

import SwiftUI
import UniformTypeIdentifiers
import PhosphorSwift

/// Two-step first-launch flow: display count, then a choice of images or a video that opens the editor.
struct WizardView: View {
    @Bindable var navigation: AppNavigation
    @State private var settings = AppSettings.shared
    @State private var step = 1
    @State private var displayCount = NSScreen.screens.count
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            // Step indicators
            HStack(spacing: 6) {
                ForEach(1...2, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i <= step ? Color.cdAccent : Color.cdBorder)
                        .frame(width: 24, height: 4)
                }
            }
            .padding(.top, 24)

            Spacer()

            if step == 1 {
                welcomeStep
            } else {
                pickImageStep
            }

            Spacer()

            // Navigation buttons
            HStack {
                if step > 1 {
                    Button(action: { withAnimation { step -= 1 } }) {
                        Text("← Back")
                            .font(.cd(.subheadline))
                            .foregroundStyle(Color.cdTextTertiary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if step == 1 {
                    Button("Continue") {
                        withAnimation { step = 2 }
                    }
                    .buttonStyle(CoolDarkButtonStyle(isPrimary: true))
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.cdBgPrimary)
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            MonitorPairIllustration()

            Text("Welcome to SpreadPaper")
                .font(.cd(.largeTitle, .bold))
                .foregroundStyle(Color.cdTextPrimary)

            Text("One wallpaper across all your monitors.\nPick an image or a video and position it.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Text(DisplayInfo.countLabel(displayCount))
                .font(.cd(.callout, .semibold))
                .foregroundStyle(Color.cdAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Color.cdBgElevated)
                .clipShape(Capsule())
        }
    }

    private var pickImageStep: some View {
        VStack(spacing: 12) {
            Text("Choose your wallpaper")
                .font(.cd(.title, .bold))
                .foregroundStyle(Color.cdTextPrimary)

            Text("Two or more images make a dynamic wallpaper.\nA video plays on a loop.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            // Drop zone
            Button(action: pickImage) {
                VStack(spacing: 10) {
                    Color.cdAccent
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            Ph.arrowDown.bold
                                .cdIcon(Color.cdTextPrimary, size: 22)
                        }

                    Text("Drop images or a video here")
                        .font(.cd(.body))
                        .foregroundStyle(Color.cdTextSecondary)

                    Text("or browse files")
                        .font(.cd(.callout))
                        .foregroundStyle(Color.cdAccent)
                }
                .frame(maxWidth: 300)
                .padding(.vertical, 28)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
                        .foregroundStyle(isDropTargeted ? Color.cdAccent : Color.cdBorder)
                )
                .background(Color.cdBgElevated.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
            .dropDestination(for: URL.self) { urls, _ in
                acceptDrop(urls)
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
        }
    }

    /// Opens a multi-select panel for images and movies and hands the chosen files to the editor.
    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie]
        panel.allowsMultipleSelection = true
        panel.message = "Select images or a video"
        guard panel.runModal() == .OK else { return }
        openEditor(with: panel.urls)
    }

    /// Opens the editor with the dropped files; refuses drops that carry no image or video.
    private func acceptDrop(_ urls: [URL]) -> Bool {
        openEditor(with: urls)
    }

    /// Finishes the wizard and hands the files to the editor `WizardPick` names for them.
    /// Returns false, leaving the wizard up, when none of them can be a wallpaper.
    @discardableResult
    private func openEditor(with urls: [URL]) -> Bool {
        guard let pick = WizardPick.editor(for: urls) else { return false }
        settings.hasCompletedWizard = true
        navigation.navigateToNewEditor(type: pick.type, imageURLs: pick.urls)
        return true
    }
}

/// What the files chosen in the wizard open.
enum WizardPick {
    /// The editor kind for a pick and the files it takes, or nil when none can be a wallpaper.
    /// One image is static and several are a schedule. A pick of videos alone opens the video
    /// editor with the first, since a video wallpaper loops one. Images win a mixed pick,
    /// which sets aside the fewest of the files chosen.
    nonisolated static func editor(for urls: [URL]) -> (type: WallpaperType, urls: [URL])? {
        let images = ImageFileFilter.imageURLs(from: urls)
        if !images.isEmpty {
            return (images.count == 1 ? .standard : .dynamic, images)
        }
        guard let video = ImageFileFilter.videoURLs(from: urls).first else { return nil }
        return (.video, [video])
    }
}

/// Two monitors side by side showing one photograph spread across both.
/// The scene runs on behind the gap, as the app spreads a wallpaper.
private struct MonitorPairIllustration: View {
    /// Size of one monitor panel.
    private let panel = CGSize(width: 80, height: 52)

    /// Space between the two panels, which the scene runs on behind.
    private let gap: CGFloat = 3

    /// Size of the scene both panels are cut from.
    private var spread: CGSize {
        CGSize(width: panel.width * 2 + gap, height: panel.height)
    }

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<2, id: \.self) { index in
                SpreadPhoto(
                    slice: PanelSlice(
                        spread: spread,
                        frame: CGRect(
                            x: (panel.width + gap) * CGFloat(index),
                            y: 0,
                            width: panel.width,
                            height: panel.height
                        )
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.cdHighlightStroke, lineWidth: 1)
                )
                .shadow(color: .cdShadowStrong, radius: 10, y: 4)
            }
        }
    }
}
