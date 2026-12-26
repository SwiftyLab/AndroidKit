import UIKit
import Photos
import PhotosUI

/// Asks for the photo library, then calls `done` on the main thread with whether it can read it.
@MainActor private func withPhotoAccess(_ done: @escaping @MainActor (Bool) -> Void) {
    PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
        DispatchQueue.main.async { done(status == .authorized || status == .limited) }
    }
}

/// The library's albums (its folders) and smart albums, each with its count; tapping one shows its photos.
final class PhotoAlbumsDemoViewController: UITableViewController {
    private var sections: [(title: String, albums: [PHAssetCollection])] = []
    private var message = "Asking for access to photos..."

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Photo albums"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "album")
        withPhotoAccess { granted in
            if granted { self.reload() } else {
                self.message = "Access to photos was denied."
                self.tableView.reloadData()
            }
        }
    }

    private func reload() {
        func list(_ result: PHFetchResult<PHAssetCollection>) -> [PHAssetCollection] {
            var albums: [PHAssetCollection] = []
            result.enumerateObjects { album, _, _ in albums.append(album) }
            return albums
        }
        sections = [
            ("Smart albums", list(PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil))),
            ("Albums", list(PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil))),
        ]
        message = ""
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { max(sections.count, 1) }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections.isEmpty ? 0 : sections[section].albums.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections.isEmpty ? message : sections[section].title
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "album", for: indexPath)
        let album = sections[indexPath.section].albums[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = album.localizedTitle ?? "Untitled"
        let count = PHAsset.fetchAssets(in: album, options: nil).count
        let latest = album.endDate.map { " · latest \(DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none))" } ?? ""
        content.secondaryText = "\(count) items\(latest)"
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(PhotoGridDemoViewController(album: sections[indexPath.section].albums[indexPath.row]), animated: true)
    }
}

/// An album's photos and videos as thumbnails, newest first, loaded by PHCachingImageManager.
final class PhotoGridDemoViewController: UICollectionViewController {
    private let album: PHAssetCollection
    private var assets = PHFetchResult<PHAsset>()
    private let images = PHCachingImageManager()

    init(album: PHAssetCollection) {
        self.album = album
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 100, height: 100)
        layout.minimumInteritemSpacing = 2
        layout.minimumLineSpacing = 2
        super.init(collectionViewLayout: layout)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = album.localizedTitle
        collectionView.backgroundColor = .systemBackground
        collectionView.register(PhotoGridCell.self, forCellWithReuseIdentifier: "photo")
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        assets = PHAsset.fetchAssets(in: album, options: options)
    }

    override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { assets.count }

    override func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "photo", for: indexPath) as! PhotoGridCell
        let asset = assets[indexPath.item]
        cell.identifier = asset.localIdentifier
        cell.badge.text = asset.mediaType == .video ? String(format: "%d:%02d", Int(asset.duration) / 60, Int(asset.duration) % 60) : nil
        let scale = UIScreen.main.scale
        images.requestImage(for: asset, targetSize: CGSize(width: 100 * scale, height: 100 * scale), contentMode: .aspectFill, options: nil) { image, _ in
            guard cell.identifier == asset.localIdentifier else { return }
            cell.imageView.image = image
        }
        return cell
    }

    override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        navigationController?.pushViewController(PhotoDetailsDemoViewController(asset: assets[indexPath.item]), animated: true)
    }
}

private final class PhotoGridCell: UICollectionViewCell {
    let imageView = UIImageView()
    let badge = UILabel()
    var identifier: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = .secondarySystemBackground
        imageView.frame = contentView.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(imageView)
        badge.font = .boldSystemFont(ofSize: 11)
        badge.textColor = .white
        badge.frame = CGRect(x: 4, y: frame.height - 18, width: frame.width - 8, height: 14)
        badge.textAlignment = .right
        contentView.addSubview(badge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
        badge.text = nil
    }
}

/// One photo (the newest, unless one is given) with what Photos knows about it: its resource, dates, size,
/// location and the original file a content editing input hands over.
final class PhotoDetailsDemoViewController: UIViewController {
    private var asset: PHAsset?
    private let imageView = UIImageView()
    private let details = UILabel()

    init(asset: PHAsset? = nil) {
        self.asset = asset
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Photo details"
        view.backgroundColor = .systemBackground
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .secondarySystemBackground
        details.numberOfLines = 0
        details.font = .systemFont(ofSize: 14)
        let stack = UIStackView(arrangedSubviews: [imageView, details])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            imageView.heightAnchor.constraint(equalToConstant: 240),
        ])
        details.text = "Asking for access to photos..."
        withPhotoAccess { granted in
            guard granted else {
                self.details.text = "Access to photos was denied."
                return
            }
            if self.asset == nil {
                let options = PHFetchOptions()
                options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                options.fetchLimit = 1
                self.asset = PHAsset.fetchAssets(with: .image, options: options).firstObject
            }
            self.show()
        }
    }

    private func show() {
        guard let asset else {
            details.text = "The library has no photos."
            return
        }
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 800, height: 800), contentMode: .aspectFit,
                                              options: nil) { image, _ in
            self.imageView.image = image
        }
        let resource = PHAssetResource.assetResources(for: asset).first
        var lines = [
            "File: \(resource?.filename ?? "-") (\(resource?.contentType.identifier ?? "unknown type"))",
            "Size: \(asset.pixelWidth) × \(asset.pixelHeight)",
            "Taken: \(asset.creationDate.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short) } ?? "-")",
            "Favorite: \(asset.isFavorite ? "yes" : "no")",
            "Location: \(asset.location.map { String(format: "%.4f, %.4f", $0.coordinate.latitude, $0.coordinate.longitude) } ?? "none")",
        ]
        let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        lines.append("In album: \(albums.firstObject?.localizedTitle ?? "-")")
        details.text = lines.joined(separator: "\n")

        let options = PHContentEditingInputRequestOptions()
        options.skipsDisplaySizeImage = true
        asset.requestContentEditingInput(with: options) { input, _ in
            let url = input?.fullSizeImageURL
            let bytes = url.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.size] as? Int }
            lines.append("Original for editing: \(bytes.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "unavailable")")
            self.details.text = lines.joined(separator: "\n")
            if let url { try? FileManager.default.removeItem(at: url) }
        }
    }
}

/// The newest motion photo in the library as a Live Photo: press it, or use the buttons, to play its video.
final class LivePhotoDemoViewController: UIViewController, PHLivePhotoViewDelegate {
    private let livePhotoView = PHLivePhotoView()
    private let details = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Live Photos"
        view.backgroundColor = .systemBackground
        livePhotoView.contentMode = .scaleAspectFit
        livePhotoView.backgroundColor = .secondarySystemBackground
        livePhotoView.delegate = self
        let badge = UIImageView(image: PHLivePhotoView.livePhotoBadgeImage(options: .overContent))
        badge.frame.origin = CGPoint(x: 8, y: 8)
        livePhotoView.addSubview(badge)
        details.numberOfLines = 0
        details.font = .systemFont(ofSize: 14)
        let full = UIButton(type: .system)
        full.setTitle("Play", for: .normal)
        full.addAction(UIAction { [weak self] _ in self?.livePhotoView.startPlayback(with: .full) }, for: .touchUpInside)
        let hint = UIButton(type: .system)
        hint.setTitle("Hint", for: .normal)
        hint.addAction(UIAction { [weak self] _ in self?.livePhotoView.startPlayback(with: .hint) }, for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [full, hint])
        buttons.distribution = .fillEqually
        let stack = UIStackView(arrangedSubviews: [livePhotoView, buttons, details])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            livePhotoView.heightAnchor.constraint(equalToConstant: 320),
        ])
        details.text = "Asking for access to photos..."
        withPhotoAccess { granted in
            guard granted else {
                self.details.text = "Access to photos was denied."
                return
            }
            self.details.text = "Looking for a motion photo..."
            DispatchQueue.global().async {
                // Reading each photo's metadata takes a moment: look through the newest ones off the main thread.
                let options = PHFetchOptions()
                options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                options.fetchLimit = 100
                let photos = PHAsset.fetchAssets(with: .image, options: options)
                let found = (0..<photos.count).lazy.map { photos[$0] }.first { $0.mediaSubtypes.contains(.photoLive) }
                nonisolated(unsafe) let asset = found
                DispatchQueue.main.async { self.show(asset) }
            }
        }
    }

    private func show(_ asset: PHAsset?) {
        guard let asset else {
            details.text = "None of the newest 100 photos is a motion photo. Take one with a camera that records them."
            return
        }
        let resources = PHAssetResource.assetResources(for: asset)
        let lines = resources.map { "\($0.type == .pairedVideo ? "Paired video" : "Photo"): \($0.filename ?? "-")" }
        details.text = (lines + ["Loading the Live Photo..."]).joined(separator: "\n")
        PHImageManager.default().requestLivePhoto(for: asset, targetSize: CGSize(width: 1000, height: 1000), contentMode: .aspectFit,
                                                  options: nil) { livePhoto, info in
            guard let livePhoto else {
                let error = info?[PHLivePhotoInfoErrorKey] as? NSError
                self.details.text = (lines + ["Couldn't load it: \(error?.localizedDescription ?? "unknown error")"]).joined(separator: "\n")
                return
            }
            self.livePhotoView.livePhoto = livePhoto
            self.details.text = (lines + ["\(Int(livePhoto.size.width)) × \(Int(livePhoto.size.height)). Press and hold to play."])
                .joined(separator: "\n")
        }
    }

    func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {
        details.text = (details.text ?? "") + (playbackStyle == .hint ? "\nHint played." : "\nPlayed.")
    }
}
