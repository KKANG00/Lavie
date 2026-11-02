//
//  PhotoLibrary.swift
//  Lavie
//
//  사진첩 읽기 (PRD §4.5). 원본은 복사하지 않고 localIdentifier + 작은 썸네일만 저장한다.
//  스크린샷은 그날 사진에서 뺀다.
//

import Photos
import UIKit

enum PhotoAccess {
    case notDetermined, granted, limited, denied

    var canRead: Bool { self == .granted || self == .limited }
}

@MainActor
enum PhotoLibrary {
    static var access: PhotoAccess {
        map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    static func requestAccess() async -> PhotoAccess {
        let access = map(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
        NotificationCenter.default.post(name: .permissionsChanged, object: nil)
        return access
    }

    private static func map(_ status: PHAuthorizationStatus) -> PhotoAccess {
        switch status {
        case .authorized: .granted
        case .limited: .limited
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    /// 그날 찍은 사진 (스크린샷 제외, 시간순)
    static func dayPhotos(for date: Date) -> [PhotoRef] {
        guard access.canRead else { return [] }
        let start = date.startOfDay
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "creationDate >= %@ AND creationDate < %@ AND (mediaSubtypes & %d) == 0",
            start as NSDate, start.adding(days: 1) as NSDate,
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.fetchLimit = 300
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var photos: [PhotoRef] = []
        result.enumerateObjects { asset, _, _ in
            photos.append(PhotoRef(
                localIdentifier: asset.localIdentifier,
                takenAt: asset.creationDate ?? start,
                latitude: asset.location?.coordinate.latitude,
                longitude: asset.location?.coordinate.longitude
            ))
        }
        return photos
    }

    /// 사진첩에서 고른 사진(다른 날 포함)을 PhotoRef로
    static func photoRefs(for identifiers: [String]) -> [PhotoRef] {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var photos: [PhotoRef] = []
        result.enumerateObjects { asset, _, _ in
            photos.append(PhotoRef(
                localIdentifier: asset.localIdentifier,
                takenAt: asset.creationDate ?? .now,
                latitude: asset.location?.coordinate.latitude,
                longitude: asset.location?.coordinate.longitude
            ))
        }
        return photos
    }

    private static let manager = PHCachingImageManager()

    /// 화면 표시용 이미지. 사진첩에 없으면 nil
    /// exact: 요청한 크기 그대로 받는다 (공유 카드처럼 크게 그릴 때. 기본은 빠른 근사 크기)
    static func image(for localIdentifier: String, side: CGFloat, exact: Bool = false) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject else {
            return nil
        }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = exact ? .exact : .fast
        options.isNetworkAccessAllowed = true
        let scale = UIScreen.main.scale
        let size = CGSize(width: side * scale, height: side * scale)
        return await withCheckedContinuation { continuation in
            manager.requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    /// 블록에 붙은 사진 중 썸네일이 없는 것을 채운다
    static func fillThumbnails(in blocks: [Block]) async {
        for block in blocks where block.photos.contains(where: { $0.thumbnail == nil && !$0.localIdentifier.hasPrefix("sample-") }) {
            block.photos = await withThumbnails(block.photos)
        }
    }

    /// 기록에 같이 저장할 작은 썸네일 (원본이 지워져도 남는다)
    static func withThumbnails(_ photos: [PhotoRef]) async -> [PhotoRef] {
        var result: [PhotoRef] = []
        for var photo in photos {
            if photo.thumbnail == nil, !photo.localIdentifier.hasPrefix("sample-"), let image = await image(for: photo.localIdentifier, side: 120) {
                photo.thumbnail = image.jpegData(compressionQuality: 0.7)
            }
            result.append(photo)
        }
        return result
    }
}
