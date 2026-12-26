import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var contactsPhotos: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Contacts", subtitle: "CNContactStore: search, sort, add and delete contacts",
                          make: { ContactsListDemoViewController() }),
            FrameworkDemo(title: "Contact cards", subtitle: "CNContactFormatter, CNPostalAddressFormatter and vCards",
                          make: { ContactCardDemoViewController() }),
            FrameworkDemo(title: "Photo albums", subtitle: "PHAssetCollection: folders and smart albums with their photos",
                          make: { PhotoAlbumsDemoViewController() }),
            FrameworkDemo(title: "Photo details", subtitle: "PHAssetResource, location and a content editing input",
                          make: { PhotoDetailsDemoViewController() }),
            FrameworkDemo(title: "Live Photos", subtitle: "A motion photo in PHLivePhotoView, with its paired video resource",
                          make: { LivePhotoDemoViewController() }),
        ]
    }
}
