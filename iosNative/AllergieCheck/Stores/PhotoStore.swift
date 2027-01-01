// PhotoStore.swift — Profile photos, kept on this phone only

import Observation
import UIKit

@MainActor
@Observable
final class PhotoStore {
    static let shared = PhotoStore()

    private var photos: [String: UIImage] = [:]
    private let folder = URL.applicationSupportDirectory.appending(path: "ProfilePhotos")

    private init() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            guard let data = try? Data(contentsOf: file), let photo = UIImage(data: data) else { continue }
            photos[file.deletingPathExtension().lastPathComponent] = photo
        }
    }

    func photo(of id: String) -> UIImage? { photos[id] }

    /// Keeps a small square from the middle of the picture. Returns false when it cannot be read or saved.
    func save(_ data: Data, for id: String) -> Bool {
        guard let original = UIImage(data: data), original.size.width > 0, original.size.height > 0 else { return false }
        let side: CGFloat = 360
        let scale = side / min(original.size.width, original.size.height)
        let size = CGSize(width: original.size.width * scale, height: original.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Drawing the picture again also leaves out its hidden data, such as the place where it was taken
        let photo = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            original.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                                     width: size.width, height: size.height))
        }
        guard let jpeg = photo.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try jpeg.write(to: file(id), options: .atomic)
        } catch {
            return false
        }
        photos[id] = photo
        return true
    }

    func remove(_ id: String) {
        guard photos[id] != nil else { return }
        try? FileManager.default.removeItem(at: file(id))
        photos[id] = nil
    }

    private func file(_ id: String) -> URL { folder.appending(path: id + ".jpg") }
}
