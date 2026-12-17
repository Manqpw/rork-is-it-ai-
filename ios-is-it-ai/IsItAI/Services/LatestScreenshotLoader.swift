import Foundation
import Photos

/// Reads the newest screenshots from Photos for the App Shortcut that ships with the app.
enum LatestScreenshotLoader {
    static var authorization: PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    static var isAllowed: Bool {
        authorization == .authorized || authorization == .limited
    }

    static var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    /// Asks for Photos access when it has not been decided yet.
    @discardableResult
    static func requestAccess() async -> Bool {
        switch authorization {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let next = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return next == .authorized || next == .limited
        default:
            return false
        }
    }

    /// Newest screenshots first, with image data, only when the newest one is fresh.
    /// Retries briefly so a screenshot saved a moment ago can appear.
    static func loadFresh(wantsSecond: Bool) async -> (first: Data, second: Data?)? {
        guard await requestAccess() else { return nil }
        for _ in 0..<6 {
            if let found = await fetchFresh(wantsSecond: wantsSecond) {
                return found
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
        return nil
    }

    private static func fetchFresh(wantsSecond: Bool) async -> (first: Data, second: Data?)? {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 8
        options.predicate = NSPredicate(
            format: "(mediaSubtype & %d) != 0",
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        let fetched = PHAsset.fetchAssets(with: .image, options: options)
        var assets: [PHAsset] = []
        fetched.enumerateObjects { asset, _, stop in
            assets.append(asset)
            if assets.count >= 2 { stop.pointee = true }
        }
        let indexes = FreshScreenshotRule.acceptedIndexes(
            createdDates: assets.map(\.creationDate),
            wantsSecond: wantsSecond
        )
        guard let firstIndex = indexes.first, let first = await imageData(for: assets[firstIndex]) else {
            return nil
        }
        var second: Data?
        if indexes.count > 1 {
            second = await imageData(for: assets[indexes[1]])
        }
        return (first, second)
    }

    private static func imageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            options.version = .current
            options.isSynchronous = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }
}
