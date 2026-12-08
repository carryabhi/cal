import Foundation
import CryptoKit
import UIKit
import AVFoundation

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var body: String
    var modified: Date
}

/// A hidden photo or video.
struct PhotoItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var added: Date
    var isVideo: Bool? = nil
    var ext: String? = nil

    var video: Bool { isVideo == true }
}

/// Decrypted copies of videos live here only while one is playing.
private let playbackFolder = FileManager.default.temporaryDirectory
    .appendingPathComponent("vault-playback", isDirectory: true)

/// Everything in the vault. Every file on disk is AES-GCM encrypted and also
/// protected by iOS file protection (unreadable while the phone is locked).
@MainActor
final class VaultStore: ObservableObject {
    @Published private(set) var notes: [Note] = []
    @Published private(set) var photos: [PhotoItem] = []

    private let key: SymmetricKey
    private let root: URL
    private let thumbCache = NSCache<NSString, UIImage>()

    init() {
        key = VaultKey.load()
        root = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vault", isDirectory: true)
        createFolders()
        try? FileManager.default.removeItem(at: playbackFolder)
        notes = (try? readJSON([Note].self, from: "notes.bin")) ?? []
        photos = (try? readJSON([PhotoItem].self, from: "photos.bin")) ?? []
    }

    deinit {
        // Vault locked: remove any decrypted video copies.
        try? FileManager.default.removeItem(at: playbackFolder)
    }

    // MARK: Notes

    var sortedNotes: [Note] { notes.sorted { $0.modified > $1.modified } }

    func note(id: UUID) -> Note? { notes.first { $0.id == id } }

    func newNote() -> Note {
        let note = Note(title: "", body: "", modified: .now)
        notes.insert(note, at: 0)
        saveNotes()
        return note
    }

    func update(_ note: Note) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        var changed = note
        changed.modified = .now
        notes[index] = changed
        saveNotes()
    }

    func deleteNote(_ id: UUID) {
        notes.removeAll { $0.id == id }
        saveNotes()
    }

    // MARK: Photos

    @discardableResult
    func addPhoto(_ data: Data) -> Bool {
        guard let image = UIImage(data: data) else { return false }
        let item = PhotoItem(added: .now)
        do {
            try write(data, to: "photos/\(item.id).bin")
            saveThumbnail(Self.makeThumbnail(image), for: item)
            photos.insert(item, at: 0)
            savePhotos()
            return true
        } catch {
            print("Could not save photo: \(error)")
            return false
        }
    }

    func fullImage(for item: PhotoItem) -> UIImage? {
        guard let data = try? read("photos/\(item.id).bin") else { return nil }
        return UIImage(data: data)
    }

    // MARK: Videos

    /// Encrypts a video file into the vault (in chunks, so big videos don't use much memory),
    /// then deletes the unencrypted source file.
    @discardableResult
    func addVideo(from source: URL) async -> Bool {
        defer { try? FileManager.default.removeItem(at: source) }
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension.lowercased()
        let item = PhotoItem(added: .now, isVideo: true, ext: ext)
        let destination = root.appendingPathComponent("photos/\(item.id).bin")
        let key = self.key
        let thumb = await Self.videoThumbnail(source)
        do {
            try await Task.detached(priority: .userInitiated) {
                try VaultStore.encryptFile(from: source, to: destination, key: key)
            }.value
            if let thumb { saveThumbnail(thumb, for: item) }
            photos.insert(item, at: 0)
            savePhotos()
            return true
        } catch {
            print("Could not save video: \(error)")
            try? FileManager.default.removeItem(at: destination)
            return false
        }
    }

    /// Decrypts a video to a temporary file for playback. Call `removePlaybackCopies()` afterwards.
    func playableURL(for item: PhotoItem) async -> URL? {
        let source = root.appendingPathComponent("photos/\(item.id).bin")
        let destination = playbackFolder.appendingPathComponent("\(item.id).\(item.ext ?? "mov")")
        if FileManager.default.fileExists(atPath: destination.path) { return destination }
        try? FileManager.default.createDirectory(at: playbackFolder, withIntermediateDirectories: true)
        let key = self.key
        do {
            try await Task.detached(priority: .userInitiated) {
                try VaultStore.decryptFile(from: source, to: destination, key: key)
            }.value
            return destination
        } catch {
            print("Could not open video: \(error)")
            try? FileManager.default.removeItem(at: destination)
            return nil
        }
    }

    func removePlaybackCopies() {
        try? FileManager.default.removeItem(at: playbackFolder)
    }

    // MARK: Shared photo/video helpers

    func thumbnail(for item: PhotoItem) -> UIImage? {
        let cacheKey = item.id.uuidString as NSString
        if let cached = thumbCache.object(forKey: cacheKey) { return cached }
        guard let data = try? read("thumbs/\(item.id).bin"),
              let image = UIImage(data: data) else { return nil }
        thumbCache.setObject(image, forKey: cacheKey)
        return image
    }

    func deletePhoto(_ item: PhotoItem) {
        try? FileManager.default.removeItem(at: root.appendingPathComponent("photos/\(item.id).bin"))
        try? FileManager.default.removeItem(at: root.appendingPathComponent("thumbs/\(item.id).bin"))
        thumbCache.removeObject(forKey: item.id.uuidString as NSString)
        photos.removeAll { $0.id == item.id }
        savePhotos()
    }

    private func saveThumbnail(_ thumb: UIImage, for item: PhotoItem) {
        if let jpeg = thumb.jpegData(compressionQuality: 0.75) {
            try? write(jpeg, to: "thumbs/\(item.id).bin")
        }
        thumbCache.setObject(thumb, forKey: item.id.uuidString as NSString)
    }

    // MARK: Erase

    func eraseAll() {
        try? FileManager.default.removeItem(at: root)
        removePlaybackCopies()
        createFolders()
        thumbCache.removeAllObjects()
        notes = []
        photos = []
    }

    // MARK: Encrypted storage

    private func createFolders() {
        for folder in ["photos", "thumbs"] {
            try? FileManager.default.createDirectory(
                at: root.appendingPathComponent(folder, isDirectory: true),
                withIntermediateDirectories: true)
        }
    }

    private func saveNotes() { writeJSON(notes, to: "notes.bin") }
    private func savePhotos() { writeJSON(photos, to: "photos.bin") }

    private func write(_ data: Data, to path: String) throws {
        guard let sealed = try AES.GCM.seal(data, using: key).combined else {
            throw CocoaError(.fileWriteUnknown)
        }
        try sealed.write(to: root.appendingPathComponent(path),
                         options: [.atomic, .completeFileProtection])
    }

    private func read(_ path: String) throws -> Data {
        let sealed = try Data(contentsOf: root.appendingPathComponent(path))
        return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
    }

    private func writeJSON<T: Encodable>(_ value: T, to path: String) {
        do {
            try write(JSONEncoder().encode(value), to: path)
        } catch {
            print("Could not save \(path): \(error)")
        }
    }

    private func readJSON<T: Decodable>(_ type: T.Type, from path: String) throws -> T {
        try JSONDecoder().decode(type, from: read(path))
    }

    // MARK: Chunked file encryption (for videos)

    /// File format: repeated [4-byte length][AES-GCM sealed chunk].
    nonisolated static func encryptFile(from source: URL, to destination: URL, key: SymmetricKey) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: destination.path, contents: nil,
                                       attributes: [.protectionKey: FileProtectionType.complete])
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }

        while let chunk = try input.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            try autoreleasepool {
                guard let sealed = try AES.GCM.seal(chunk, using: key).combined else {
                    throw CocoaError(.fileWriteUnknown)
                }
                let length = UInt32(sealed.count)
                let header = Data([UInt8(length >> 24 & 0xFF), UInt8(length >> 16 & 0xFF),
                                   UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF)])
                try output.write(contentsOf: header)
                try output.write(contentsOf: sealed)
            }
        }
    }

    nonisolated static func decryptFile(from source: URL, to destination: URL, key: SymmetricKey) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        FileManager.default.createFile(atPath: destination.path, contents: nil,
                                       attributes: [.protectionKey: FileProtectionType.complete])
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }

        while let header = try input.read(upToCount: 4), header.count == 4 {
            let length = header.reduce(0) { ($0 << 8) | Int($1) }
            guard let sealed = try input.read(upToCount: length), sealed.count == length else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try autoreleasepool {
                let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
                try output.write(contentsOf: plain)
            }
        }
    }

    // MARK: Thumbnails

    nonisolated static func videoThumbnail(_ url: URL) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 400, height: 400)
        guard let result = try? await generator.image(at: .zero) else { return nil }
        return UIImage(cgImage: result.image)
    }

    private static func makeThumbnail(_ image: UIImage, maxSide: CGFloat = 400) -> UIImage {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
