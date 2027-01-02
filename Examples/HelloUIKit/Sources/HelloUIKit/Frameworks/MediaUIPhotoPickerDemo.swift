import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Picks photos or videos with the system picker: a filter, a limit, the results with their identifiers, the first
/// image, and its thumbnail.
final class MediaUIPhotoPickerDemoViewController: MediaUIDemoBase, PHPickerViewControllerDelegate {
    private let kind = UISegmentedControl(items: ["Images", "Videos", "Both", "Portrait"])
    private let limitLabel = UILabel()
    private var limit = 3
    private let libraryToggle = UISwitch()
    private let imageView = UIImageView()
    private let thumbnailView = UIImageView()
    private var resultLabel = UILabel()
    private var thumbnailLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        header("What to offer")
        kind.selectedSegmentIndex = 0
        stack.addArrangedSubview(kind)

        let stepper = UIStepper()
        stepper.minimumValue = 0
        stepper.maximumValue = 10
        stepper.value = Double(limit)
        stepper.addAction(UIAction { [weak self] action in
            guard let self, let stepper = action.sender as? UIStepper else { return }
            self.limit = Int(stepper.value)
            self.updateLimitLabel()
        }, for: .valueChanged)
        updateLimitLabel()
        stack.addArrangedSubview(row(limitLabel, stepper))

        let libraryLabel = UILabel()
        libraryLabel.text = "Return asset identifiers"
        libraryToggle.isOn = true
        stack.addArrangedSubview(row(libraryLabel, libraryToggle))

        button("Pick from the photo library") { [weak self] in self?.pick() }
        note("Android shows its own photo picker; the picked files come back as item providers, copied into the app's temporary folder.")

        header("Results")
        resultLabel = note("Nothing picked yet.")
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .secondarySystemBackground
        imageView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        stack.addArrangedSubview(imageView)

        header("Thumbnail")
        thumbnailLabel = note("The first image's small thumbnail appears here.")
        thumbnailView.contentMode = .center
        thumbnailView.heightAnchor.constraint(equalToConstant: 130).isActive = true
        stack.addArrangedSubview(thumbnailView)
    }

    private func row(_ left: UIView, _ right: UIView) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [left, right])
        row.axis = .horizontal
        row.distribution = .equalSpacing
        return row
    }

    private func updateLimitLabel() {
        limitLabel.text = limit == 0 ? "Selection limit: none" : "Selection limit: \(limit)"
    }

    private func pick() {
        var configuration = libraryToggle.isOn ? PHPickerConfiguration(photoLibrary: .shared()) : PHPickerConfiguration()
        configuration.selectionLimit = limit
        switch kind.selectedSegmentIndex {
        case 0: configuration.filter = .images
        case 1: configuration.filter = .videos
        case 3:
            if #available(iOS 27.3, *) { configuration.filter = .portraitAspectRatio } else { configuration.filter = .images }
        default: configuration.filter = .any(of: [.images, .videos])
        }
        configuration.preferredAssetRepresentationMode = .current
        if #available(iOS 27.3, *) { configuration.title = "Choose for the demo" }
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard !results.isEmpty else {
            resultLabel.text = "Cancelled: no results."
            return
        }
        let lines = results.enumerated().map { index, result in
            let types = result.itemProvider.registeredTypeIdentifiers.joined(separator: ", ")
            let name = result.itemProvider.suggestedName ?? "?"
            return "\(index + 1). \(name) [\(types)]" + (result.assetIdentifier.map { "\n   id: \($0)" } ?? "")
        }
        resultLabel.text = "\(results.count) picked:\n" + lines.joined(separator: "\n")
        imageView.image = nil
        thumbnailView.image = nil
        guard let first = results.first(where: { $0.itemProvider.canLoadObject(ofClass: UIImage.self) }) else {
            thumbnailLabel.text = "No image among the results."
            return
        }
        first.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
            let image = object as? UIImage
            DispatchQueue.main.async {
                self?.imageView.image = image
                if image == nil { self?.resultLabel.text = (self?.resultLabel.text ?? "") + "\nLoading failed: \(error.map { "\($0)" } ?? "?")" }
            }
        }
        if #available(iOS 27.3, *) {
            first.requestThumbnailImageURL(preferredSize: .small) { [weak self] result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let url):
                        let image = UIImage(contentsOfFile: url.path)
                        self?.thumbnailView.image = image
                        let size = image.map { "\(Int($0.size.width * $0.scale))×\(Int($0.size.height * $0.scale)) px" } ?? "?"
                        self?.thumbnailLabel.text = "\(url.lastPathComponent), \(size)"
                    case .failure(let error):
                        self?.thumbnailLabel.text = "No thumbnail: \(error.localizedDescription)"
                    }
                }
            }
        }
    }
}
