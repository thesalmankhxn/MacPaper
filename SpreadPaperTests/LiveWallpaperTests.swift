import AppKit
import AVFoundation
import CoreMedia
import CoreServices
import CoreVideo
import Foundation
import Testing
@testable import SpreadPaper

/// The parts of the video wallpaper that run without a window: the poster frame,
/// the pause rule and the test for a launch at login.
@MainActor
struct LiveWallpaperTests {
    /// Writes a three-frame H.264 movie of the given size to a temporary file.
    private func makeVideo(width: Int, height: Int) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "LiveWallpaperTests-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<3 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    @Test func thePosterIsTheVideosFirstFrameAtFullSize() async throws {
        let url = try await makeVideo(width: 128, height: 64)
        defer { try? FileManager.default.removeItem(at: url) }
        let poster = try #require(await VideoPoster.firstFrame(of: url))
        #expect(poster.width == 128 && poster.height == 64)
    }

    @Test func aFileThatIsNoVideoHasNoPoster() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "LiveWallpaperTests-\(UUID().uuidString).mov")
        try Data("not a movie".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await VideoPoster.firstFrame(of: url) == nil)
    }

    @Test func theVideoPlaysOnlyWhileSomeoneCanSeeIt() {
        #expect(LiveWallpaperController.shouldPlay(screensAsleep: false, sessionInactive: false, anyWindowVisible: true))
        #expect(!LiveWallpaperController.shouldPlay(screensAsleep: true, sessionInactive: false, anyWindowVisible: true))
        #expect(!LiveWallpaperController.shouldPlay(screensAsleep: false, sessionInactive: true, anyWindowVisible: true))
        #expect(!LiveWallpaperController.shouldPlay(screensAsleep: false, sessionInactive: false, anyWindowVisible: false))
    }

    /// The open-application event macOS sends at launch, with or without the login-item mark.
    private func launchEvent(atLogin: Bool) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        if atLogin {
            event.setParam(
                NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)),
                forKeyword: AEKeyword(keyAEPropData)
            )
        }
        return event
    }

    @Test func aLaunchAtLoginIsToldFromOneTheUserMade() {
        #expect(AppDelegate.launchedAtLogin(launchEvent(atLogin: true)))
        #expect(!AppDelegate.launchedAtLogin(launchEvent(atLogin: false)))
        #expect(!AppDelegate.launchedAtLogin(nil))
    }
}
