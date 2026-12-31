import AVFoundation
import CoreTransferable
import PhotosUI
import UIKit

enum TaillyMedia {
    static func jpegData(
        from data: Data,
        maxDimension: CGFloat = 4_096,
        quality: CGFloat = 0.9
    ) throws -> Data {
        guard let image = UIImage(data: data) else {
            throw GraphQLError(message: "Не удалось открыть выбранное изображение.")
        }
        return try jpegData(from: image, maxDimension: maxDimension, quality: quality)
    }

    static func jpegData(
        from image: UIImage,
        maxDimension: CGFloat = 4_096,
        quality: CGFloat = 0.9
    ) throws -> Data {
        let largestSide = max(image.size.width, image.size.height)
        let normalized: UIImage
        if largestSide > maxDimension, largestSide > 0 {
            let scale = maxDimension / largestSide
            let targetSize = CGSize(
                width: max(1, (image.size.width * scale).rounded()),
                height: max(1, (image.size.height * scale).rounded())
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            normalized = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        } else {
            normalized = image
        }

        guard let data = normalized.jpegData(compressionQuality: quality) else {
            throw GraphQLError(message: "Не удалось подготовить изображение к загрузке.")
        }
        return data
    }

    static func videoMimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "mov":
            return "video/quicktime"
        case "mp4":
            return "video/mp4"
        default:
            return "video/quicktime"
        }
    }

    static func protectTemporaryFile(at url: URL) {
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: url.path
        )
    }

    static func removeTemporaryFile(at url: URL) {
        guard url.isFileURL else {
            return
        }
        let temporaryPath = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .path
        let filePath = url.resolvingSymlinksInPath().path
        guard filePath.hasPrefix(temporaryPath) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// Copies the video selected through PHPicker into app-owned temporary storage.
/// The copy prevents the upload from racing with the picker's temporary file.
struct VideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let original = received.file
            let extensionName = original.pathExtension.isEmpty ? "mov" : original.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("tailly-\(UUID().uuidString).\(extensionName)")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: original, to: destination)
            TaillyMedia.protectTemporaryFile(at: destination)
            return VideoTransferable(url: destination)
        }
    }
}
