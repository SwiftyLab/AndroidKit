import CoreImage
import UIKit

/// `CIDetector` at work: a QR code made from a message, turned and read back, and the faces in a photo from the
/// library, marked on it.
final class CryptoImageDetectorViewController: CryptoImageStackViewController, UIImagePickerControllerDelegate,
    UINavigationControllerDelegate {
    private let context = CIContext()
    private let messageField = UITextField()
    private var codeView: UIImageView!
    private var codeResult: UILabel!
    private var photoView: UIImageView!
    private var faceResult: UILabel!
    private var turn: CGFloat = 0.3

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Detectors"
        header("CIDetectorTypeQRCode")
        messageField.borderStyle = .roundedRect
        messageField.text = "https://example.com/hello"
        messageField.autocapitalizationType = .none
        stack.addArrangedSubview(messageField)
        _ = button("Make, turn and read") { [weak self] in self?.readCode() }
        codeView = imageView(height: 200)
        codeResult = resultLabel()
        header("CIDetectorTypeFace")
        _ = button("Pick a photo") { [weak self] in self?.pickPhoto() }
        photoView = imageView(height: 260)
        faceResult = resultLabel()
        faceResult.text = "Pick a photo with faces in it."
        readCode()
    }

    private func readCode() {
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data((messageField.text ?? "").utf8), forKey: "inputMessage")
        filter?.setValue("Q", forKey: "inputCorrectionLevel")
        guard let code = filter?.outputImage?.transformed(by: CGAffineTransform(scaleX: 5, y: 5)) else { return }
        let center = CGPoint(x: code.extent.midX, y: code.extent.midY)
        let turned = code.transformed(by: CGAffineTransform(translationX: center.x, y: center.y).rotated(by: turn)
            .translatedBy(x: -center.x, y: -center.y))
        let page = turned.composited(over: CIImage(color: .white).cropped(to: turned.extent.insetBy(dx: -20, dy: -20).integral))
        turn += 0.4
        codeView.image = cryptoImageRender(page, context)
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: context, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let started = Date()
        let features = detector?.features(in: page).compactMap { $0 as? CIQRCodeFeature } ?? []
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        guard let feature = features.first else {
            codeResult.text = "No code found (\(elapsed) ms)"
            return
        }
        var lines = ["Message: \(feature.messageString ?? "(not text)")", "Read in \(elapsed) ms"]
        if let descriptor = feature.symbolDescriptor {
            lines.append("Version \(descriptor.symbolVersion), mask \(descriptor.maskPattern), level \(descriptor.errorCorrectionLevel)")
        }
        lines.append("Top left \(Self.text(feature.topLeft)), bottom right \(Self.text(feature.bottomRight))")
        codeResult.text = lines.joined(separator: "\n")
    }

    private static func text(_ point: CGPoint) -> String { "(\(Int(point.x)), \(Int(point.y)))" }

    private func pickPhoto() {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
            faceResult.text = "The photo library isn't available"
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = self
        present(picker, animated: true)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        guard let picked = info[.originalImage] as? UIImage, let image = CIImage(image: picked) else { return }
        findFaces(in: image)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    private func findFaces(in image: CIImage) {
        let detector = CIDetector(ofType: CIDetectorTypeFace, context: context, options: [CIDetectorAccuracy: CIDetectorAccuracyLow])
        let faces = detector?.features(in: image).compactMap { $0 as? CIFaceFeature } ?? []
        faceResult.text = faces.isEmpty ? "No faces found" : faces.enumerated().map { index, face in
            "Face \(index + 1): \(Int(face.bounds.width))×\(Int(face.bounds.height)) at \(Self.text(face.bounds.origin))"
        }.joined(separator: "\n")
        // Draw the photo with a box around each face and dots on the eyes and mouth; Core Image's y goes up. A
        // camera photo is drawn at no more than 1600 pixels a side: at its own size and the screen's scale it would
        // take hundreds of megabytes, on iOS as here.
        let extent = image.extent
        guard let cg = context.createCGImage(image, from: extent) else { return }
        let shrink = min(1, 1600 / max(extent.width, extent.height))
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: extent.width * shrink, height: extent.height * shrink), format: format)
        photoView.image = renderer.image { drawing in
            drawing.cgContext.scaleBy(x: shrink, y: shrink)
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: extent.size))
            let flip = { (point: CGPoint) in CGPoint(x: point.x - extent.minX, y: extent.maxY - point.y) }
            let line = max(2, extent.width / 200)
            UIColor.systemYellow.setStroke()
            for face in faces {
                let corner = flip(CGPoint(x: face.bounds.minX, y: face.bounds.maxY))
                let box = UIBezierPath(rect: CGRect(origin: corner, size: face.bounds.size))
                box.lineWidth = line
                box.stroke()
                UIColor.systemRed.setFill()
                for point in [face.leftEyePosition, face.rightEyePosition, face.mouthPosition] {
                    let p = flip(point)
                    UIBezierPath(ovalIn: CGRect(x: p.x - line * 2, y: p.y - line * 2, width: line * 4, height: line * 4)).fill()
                }
            }
            _ = drawing
        }
    }
}
