import Foundation
import Testing
@testable import SpreadPaper

/// What the files chosen on the first screen open: which editor, and with which of them.
struct WizardPickTests {
    private func url(_ name: String) -> URL {
        URL(filePath: "/tmp/\(name)")
    }

    @Test func oneImageOpensAStaticEditor() throws {
        let pick = try #require(WizardPick.editor(for: [url("a.png")]))
        #expect(pick.type == .standard)
        #expect(pick.urls == [url("a.png")])
    }

    @Test func severalImagesOpenADynamicEditor() throws {
        let images = [url("a.png"), url("b.jpg"), url("c.heic")]
        let pick = try #require(WizardPick.editor(for: images))
        #expect(pick.type == .dynamic)
        #expect(pick.urls == images)
    }

    @Test func aVideoOpensAVideoEditor() throws {
        let pick = try #require(WizardPick.editor(for: [url("clip.mp4")]))
        #expect(pick.type == .video)
        #expect(pick.urls == [url("clip.mp4")])
    }

    /// A video wallpaper loops one video, so the first of several is the one it takes.
    @Test func severalVideosOpenTheFirst() throws {
        let pick = try #require(WizardPick.editor(for: [url("one.mov"), url("two.mp4")]))
        #expect(pick.type == .video)
        #expect(pick.urls == [url("one.mov")])
    }

    /// Mixed picks follow the images, which loses the fewest of the files chosen.
    @Test func imagesWinWhenAPickHoldsBoth() throws {
        let pick = try #require(WizardPick.editor(for: [url("clip.mp4"), url("a.png"), url("b.png")]))
        #expect(pick.type == .dynamic)
        #expect(pick.urls == [url("a.png"), url("b.png")])
    }

    @Test func aPickWithNothingUsableOpensNothing() {
        let web = URL(string: "https://example.com/clip.mp4")!
        #expect(WizardPick.editor(for: [url("notes.txt"), web]) == nil)
        #expect(WizardPick.editor(for: []) == nil)
    }
}
