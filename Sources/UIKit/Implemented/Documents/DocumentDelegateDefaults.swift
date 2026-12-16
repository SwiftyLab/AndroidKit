import Foundation
import UIKitFoundationShims

// Defaults of the document pickers' optional delegate methods that iOS asks `respondsToSelector:` about before
// falling back to a deprecated one: they do nothing, but tell a probe the conformer lacks them, so the picker
// calls the deprecated method only for delegates that implement just that one (as iOS does).

extension UIDocumentPickerDelegate {
    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        _optionalRequirementVoid()
    }
}

extension UIDocumentBrowserViewControllerDelegate {
    public func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        _optionalRequirementVoid()
    }
}

/// iOS's image picker dismisses itself only for a delegate that doesn't implement these; otherwise dismissing it
/// is the delegate's job.
extension UIImagePickerControllerDelegate {
    public func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        _optionalRequirementVoid()
    }

    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        _optionalRequirementVoid()
    }
}
