import AppKit
import Foundation
import Testing
@testable import SpreadPaper

/// Round-trips presets through a store in a throwaway directory.
@MainActor
struct PresetStoreTests {
    /// Fresh empty directory under the temporary directory.
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "PresetStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Static preset with fixed placement values, named for identification.
    private func samplePreset(name: String) -> SavedPreset {
        SavedPreset(
            name: name,
            imageFilename: "\(name).png",
            offsetX: 1, offsetY: 2, scale: 1.5, previewScale: 0.25, isFlipped: false
        )
    }

    @Test func missingFileLoadsNothing() throws {
        let store = PresetStore(directory: try makeTempDirectory())
        #expect(try store.load() == nil)
    }

    @Test func roundTrip() throws {
        let store = PresetStore(directory: try makeTempDirectory())
        let presets = [samplePreset(name: "a"), samplePreset(name: "b")]
        try store.save(presets)
        let loaded = try #require(try store.load())
        #expect(loaded.presets == presets)
        #expect(loaded.needsMigrationRewrite == false)
    }

    /// Issue #51: a corrupt presets file must be moved aside, never overwritten.
    @Test func corruptFileIsQuarantinedAndNotOverwritten() throws {
        let store = PresetStore(directory: try makeTempDirectory())
        let garbage = Data("{ this is not json".utf8)
        try garbage.write(to: store.fileURL)

        let manager = WallpaperManager(store: store)
        #expect(manager.presets.isEmpty)
        #expect(manager.lastError != nil, "user must be told the library failed to load")

        manager.persistPresetsPublic()

        let backup = try Data(contentsOf: store.backupURL)
        #expect(backup == garbage, "original bytes must survive in the backup file")
    }

    /// Solid 4x2 bitmap, enough for a poster.
    private func makePoster() throws -> NSImage {
        let context = try #require(CGContext(
            data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
        return NSImage(cgImage: try #require(context.makeImage()), size: NSSize(width: 4, height: 2))
    }

    @Test func savingAVideoStoresTheVideoAndItsPoster() throws {
        let dir = try makeTempDirectory()
        let store = PresetStore(directory: dir)
        let manager = WallpaperManager(store: store)
        let source = try makeTempDirectory().appending(path: "clip.mp4")
        let bytes = Data("stand-in for a video".utf8)
        try bytes.write(to: source)

        manager.saveVideoPreset(
            name: "v", videoUrl: source, poster: try makePoster(),
            offset: CGSize(width: 3, height: 4), scale: 2, previewScale: 0.5, isFlipped: true
        )

        let saved = try #require(manager.presets.last)
        #expect(saved.kind == .video)
        let videoName = try #require(saved.videoFilename)
        #expect(FilenameUtils.displayName(for: videoName) == "clip")
        #expect(videoName.hasSuffix(".mp4"))
        #expect(try Data(contentsOf: dir.appending(path: videoName)) == bytes)
        #expect(ThumbnailRenderer.pixelSize(of: manager.getImageUrl(for: saved)) == CGSize(width: 4, height: 2))
        #expect(saved.offsetX == 3 && saved.offsetY == 4 && saved.scale == 2 && saved.isFlipped)
        #expect(try store.load()?.presets == manager.presets)
    }

    /// Duplicating a preset copies no files, so both copies point at the same ones.
    @Test func deletingADuplicateKeepsTheFilesTheOtherCopyUses() throws {
        let dir = try makeTempDirectory()
        let manager = WallpaperManager(store: PresetStore(directory: dir))
        let poster = dir.appending(path: "a.png")
        let video = dir.appending(path: "a.mp4")
        try Data("p".utf8).write(to: poster)
        try Data("v".utf8).write(to: video)
        var original = samplePreset(name: "a")
        original.videoFilename = "a.mp4"
        var copy = original
        copy.id = UUID()
        manager.presets = [original, copy]

        manager.deletePreset(copy)
        #expect(FileManager.default.fileExists(atPath: poster.path))
        #expect(FileManager.default.fileExists(atPath: video.path))

        manager.deletePreset(original)
        #expect(!FileManager.default.fileExists(atPath: poster.path))
        #expect(!FileManager.default.fileExists(atPath: video.path))
    }
}
