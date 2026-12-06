import UIKit
import SwiftData

struct ImageProcessor {

    /// Compress an image by resizing the longest edge and applying JPEG compression.
    /// Typical output: 150–300 KB from a 4–12 MB original.
    static func compress(
        _ image: UIImage,
        maxDimension: CGFloat = 1200,
        quality: CGFloat = 0.72
    ) -> Data? {
        let resized = resizeImage(image, maxDimension: maxDimension)
        return resized.jpegData(compressionQuality: quality)
    }

    /// Generate a small square thumbnail for grid display.
    /// Typical output: 10–20 KB.
    static func generateThumbnail(_ image: UIImage, size: CGFloat = 200) -> Data? {
        let shortest = min(image.size.width, image.size.height)
        let cropRect = CGRect(
            x: (image.size.width - shortest) / 2,
            y: (image.size.height - shortest) / 2,
            width: shortest,
            height: shortest
        )

        guard let cgImage = image.cgImage,
              let cropped = cgImage.cropping(to: cropRect) else {
            // Fall back to simple resize
            let resized = resizeImage(image, maxDimension: size)
            return resized.jpegData(compressionQuality: 0.7)
        }

        let croppedImage = UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
        let resized = resizeImage(croppedImage, maxDimension: size)
        return resized.jpegData(compressionQuality: 0.7)
    }

    /// Composite a markup drawing over a base photo.
    static func compositeMarkup(base: UIImage, markup: UIImage) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: base.size)
        return renderer.image { _ in
            base.draw(at: .zero)
            markup.draw(in: CGRect(origin: .zero, size: base.size))
        }
    }

    // MARK: - Private

    private static func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)

        guard longest > maxDimension else { return image }

        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

/// Saves a photo taken on a visit: on the phone now (compressed, with a thumbnail and where it was
/// taken), and queued to upload to the office when there's signal. Used by the template and install
/// visit screens. Tied to a surface, a quoted sink (cutoutId) or a checklist item when it was taken
/// for one.
enum VisitPhotoSaver {
    static func save(
        image: UIImage,
        annotationData: Data?,
        jobId: UUID,
        visitId: UUID?,
        surfaceId: UUID? = nil,
        caption: String? = nil,
        siteConditionKey: String? = nil,
        category: String = "general",
        cutoutId: UUID? = nil,
        checklistItemId: UUID? = nil,
        appState: AppState,
        context: ModelContext
    ) -> CachedPhoto? {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileId = UUID().uuidString
        let fileName = "\(fileId).jpg"
        let thumbName = "\(fileId)_thumb.jpg"
        let fileURL = documentsURL.appendingPathComponent(fileName)
        let thumbURL = documentsURL.appendingPathComponent(thumbName)

        // Compress image (1200px longest edge, 72% quality → ~150-300KB)
        guard let compressedData = ImageProcessor.compress(image) else { return nil }
        try? compressedData.write(to: fileURL)

        // Generate thumbnail (200px square → ~10-20KB)
        var thumbPath: String?
        if let thumbData = ImageProcessor.generateThumbnail(image) {
            try? thumbData.write(to: thumbURL)
            thumbPath = thumbURL.path
        }

        let hasAnnotations = annotationData != nil
        let photo = CachedPhoto(
            localFilePath: fileURL.path,
            thumbnailPath: thumbPath,
            jobId: jobId,
            visitId: visitId,
            surfaceId: surfaceId,
            caption: caption,
            latitude: appState.locationManager.latitude,
            longitude: appState.locationManager.longitude,
            hasAnnotations: hasAnnotations,
            annotationData: annotationData,
            siteConditionKey: siteConditionKey,
            category: category
        )
        photo.cutoutId = cutoutId
        photo.checklistItemId = checklistItemId
        context.insert(photo)
        try? context.save()

        // Queue upload
        let orgId = appState.organizationId?.uuidString ?? "unknown"
        let storagePath = "\(orgId)/\(jobId.uuidString)/\(fileName)"
        let thumbStoragePath = thumbPath != nil ? "\(orgId)/\(jobId.uuidString)/thumbs/\(thumbName)" : nil

        let payload = PhotoUploadPayload(
            localFilePath: fileURL.path,
            storagePath: storagePath,
            fileName: fileName,
            mimeType: "image/jpeg",
            fileSizeBytes: compressedData.count,
            organizationId: appState.organizationId ?? UUID(),
            jobId: jobId,
            visitId: visitId,
            surfaceId: surfaceId,
            uploadedBy: appState.staffId ?? UUID(),
            caption: caption,
            latitude: appState.locationManager.latitude,
            longitude: appState.locationManager.longitude,
            thumbnailLocalPath: thumbPath,
            thumbnailStoragePath: thumbStoragePath,
            hasAnnotations: hasAnnotations,
            siteConditionKey: siteConditionKey,
            category: category,
            cutoutId: cutoutId,
            checklistItemId: checklistItemId,
            accuracy: appState.locationManager.accuracy
        )
        if let data = try? JSONEncoder().encode(payload) {
            Task {
                await appState.syncEngine.queueOperation(
                    type: "upload_photo",
                    entityType: "photo",
                    entityId: photo.localId.uuidString,
                    payload: data,
                    in: context
                )
            }
        }
        return photo
    }
}
