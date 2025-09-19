import Foundation
import UIKit

final class ImageStore {
    static func imagesDirectory() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Images", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func save(image: UIImage, quality: CGFloat = 0.85) -> StoredImage? {
        let id = UUID()
        let filename = "\(id.uuidString).jpg"
        let url = Self.imagesDirectory().appendingPathComponent(filename)
        guard let data = image.jpegData(compressionQuality: quality) else { return nil }
        do {
            try data.write(to: url, options: [.atomic])
            return StoredImage(id: id, filename: filename)
        } catch {
            print("[ImageStore] Save error: \(error)")
            return nil
        }
    }

    func loadImage(for stored: StoredImage) -> UIImage? {
        let url = Self.imagesDirectory().appendingPathComponent(stored.filename)
        guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
        return img
    }
}

