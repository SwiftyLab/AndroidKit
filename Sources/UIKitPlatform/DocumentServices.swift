// System pickers, files, photos, printing, local notifications and web views: the Android activities and
// framework services UIKit's documents, media, printing and notification APIs use. Additive: a platform that has
// them conforms to `DocumentServicesProviding` (NDKPlatform does, through AndroidJNIServices' `JNIDocuments`,
// `JNINotifications` and `JNIWebViews`, which need AndroidKit's Java helpers in the APK).

/// A file a picker handed back, copied into the app's storage.
public struct PickedFile: Equatable, Sendable {
    /// The copy's path.
    public var path: String
    /// The name the provider gave it (`OpenableColumns.DISPLAY_NAME`).
    public var name: String
    public var mimeType: String?
    /// The `content://` URI it came from.
    public var sourceURI: String?
    public var isDirectory: Bool

    public init(path: String, name: String, mimeType: String? = nil, sourceURI: String? = nil, isDirectory: Bool = false) {
        self.path = path
        self.name = name
        self.mimeType = mimeType
        self.sourceURI = sourceURI
        self.isDirectory = isDirectory
    }
}

/// What a system picker (an activity started for its result) ended with.
public enum PickerResult: Equatable, Sendable {
    case picked([PickedFile])
    case cancelled
    case failed(String)
}

/// How a print job ended.
public enum PrintOutcome: Equatable, Sendable {
    /// Queued with the print service, or saved as PDF.
    case completed
    case cancelled
    case failed(String)
}

public struct CameraAvailability: Equatable, Sendable {
    public var hasCamera: Bool
    public var hasFrontCamera: Bool
    public var hasRearCamera: Bool
    public var hasFlash: Bool

    public init(hasCamera: Bool, hasFrontCamera: Bool, hasRearCamera: Bool, hasFlash: Bool) {
        self.hasCamera = hasCamera
        self.hasFrontCamera = hasFrontCamera
        self.hasRearCamera = hasRearCamera
        self.hasFlash = hasFlash
    }
}

/// The system's document, media and print UI. Every method that starts an activity returns false when it
/// couldn't (no Java helper, no activity), and then never calls its completion; otherwise the completion runs
/// once, on the main thread, when the user is done.
public protocol DocumentServices: AnyObject {
    /// The Storage Access Framework's picker (`ACTION_OPEN_DOCUMENT`, or `ACTION_OPEN_DOCUMENT_TREE` for
    /// folders) for files of `mimeTypes` (`*/*` for any), each copied into `directory`.
    func openDocuments(mimeTypes: [String], allowsMultiple: Bool, folders: Bool, initialDirectoryURI: String?, copyTo directory: String,
                       completion: @escaping (PickerResult) -> Void) -> Bool
    /// Saves copies of files where the user picks: `ACTION_CREATE_DOCUMENT` for one, a folder
    /// (`ACTION_OPEN_DOCUMENT_TREE`) for several. The result lists the files written (their URIs as `sourceURI`).
    func exportDocuments(paths: [String], mimeTypes: [String], completion: @escaping (PickerResult) -> Void) -> Bool
    /// The photo picker (`MediaStore.ACTION_PICK_IMAGES`, or `ACTION_GET_CONTENT` where it's missing), the picked
    /// items copied into `directory`. `limit` 0 means any number.
    func pickMedia(images: Bool, videos: Bool, limit: Int, copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool
    /// The camera app (`MediaStore.ACTION_IMAGE_CAPTURE` / `ACTION_VIDEO_CAPTURE`), writing to `outputPath`.
    func capture(video: Bool, front: Bool, maximumDuration: Double, outputPath: String, completion: @escaping (PickerResult) -> Void) -> Bool
    func cameraAvailability() -> CameraAvailability
    /// Adds the file to the shared photos (`MediaStore`, Pictures or Movies). The completion gets nil on
    /// success, else why it failed.
    func saveToPhotos(path: String, mimeType: String, isVideo: Bool, completion: @escaping (String?) -> Void) -> Bool
    /// Opens the file in another app (`ACTION_VIEW` through AndroidKit's file provider); with a chooser title,
    /// always through the chooser.
    func viewFile(path: String, mimeType: String, chooserTitle: String?) -> Bool
    /// The share sheet over `ACTION_SEND` / `ACTION_SEND_MULTIPLE` with files (and text).
    func shareFiles(paths: [String], mimeTypes: [String], text: String?, subject: String?, title: String?) -> Bool
    /// Prints a PDF through `PrintManager` with the system's print dialog.
    func printPDF(path: String, jobName: String, completion: @escaping (PrintOutcome) -> Void) -> Bool
    /// The app's cache directory (`Context.getCacheDir()`), for copies of picked files.
    var cacheDirectory: String? { get }
}

/// A local notification the system shows at `fireDate` (seconds since 1970), and again every `repeatInterval`.
public struct LocalNotificationRequest: Equatable, Sendable {
    public var identifier: String
    public var title: String?
    public var body: String?
    public var fireDate: Double
    /// `NSCalendar.Unit`'s raw value (era 2, year 4, month 8, day 16, hour 32, minute 64, second 128, week
    /// 8192, weekday 512...), 0 for none.
    public var repeatInterval: UInt
    /// Whether to play the default sound.
    public var playsSound: Bool
    /// What comes back when the notification is delivered or tapped (UIKit's JSON of the notification).
    public var payload: String

    public init(identifier: String, title: String?, body: String?, fireDate: Double, repeatInterval: UInt, playsSound: Bool, payload: String) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.fireDate = fireDate
        self.repeatInterval = repeatInterval
        self.playsSound = playsSound
        self.payload = payload
    }
}

/// Android's notifications, scheduled with `AlarmManager` and posted by AndroidKit's receiver.
public protocol LocalNotificationService: AnyObject {
    func schedule(_ request: LocalNotificationRequest) -> Bool
    func cancel(identifier: String)
    /// Whether the app may post notifications (`NotificationManager.areNotificationsEnabled`).
    var areNotificationsEnabled: Bool { get }
    /// Asks for `POST_NOTIFICATIONS` (API 33 and later); the completion gets whether notifications are allowed.
    func requestAuthorization(completion: @escaping (Bool) -> Void)
    /// Called with a request's payload when it fires while the app is active (it isn't shown then, as on iOS).
    var onDeliverWhileActive: ((String) -> Void)? { get set }
    /// Whether the app is in the foreground, which decides between posting and delivering.
    func setAppActive(_ active: Bool)
    /// The payload of the notification the user tapped to open or return to the app, once.
    func takeOpenedNotification() -> String?
}

/// Where a web view's navigation came from (UIWebView's `NavigationType` values).
public enum WebNavigationType: Int, Sendable {
    case linkClicked = 0, formSubmitted, backForward, reload, formResubmitted, other
}

/// An Android `WebView` shown over UIKit's window at a frame UIKit keeps it at.
public protocol WebViewHandle: AnyObject {
    /// The frame in the window's pixels.
    func setFrame(x: Int, y: Int, width: Int, height: Int)
    func setVisible(_ visible: Bool)
    func loadURL(_ url: String, headers: [String: String])
    func loadHTML(_ html: String, baseURL: String?, mimeType: String, encoding: String)
    func goBack()
    func goForward()
    func reload()
    func stopLoading()
    /// Runs script; the completion gets its result as JSON text (`null` for none), later, on the main thread.
    func evaluateJavaScript(_ script: String, completion: @escaping (String?) -> Void)
    func setScalesPageToFit(_ scales: Bool)
    func setMediaPlaybackRequiresUserGesture(_ requires: Bool)
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    var currentURL: String? { get }
    func destroy()
    /// Asked before each navigation the page starts; false cancels it.
    var shouldStartLoad: ((String, WebNavigationType) -> Bool)? { get set }
    var didStartLoad: ((String) -> Void)? { get set }
    var didFinishLoad: ((String) -> Void)? { get set }
    var didFailLoad: ((String, Int, String) -> Void)? { get set }
    /// The system's Back, pressed while the web view has the key focus: returns false when the app has nothing to
    /// go back to.
    var goBackInApp: (() -> Bool)? { get set }
}

public protocol WebViewService: AnyObject {
    func makeWebView() -> (any WebViewHandle)?
}

/// A platform with these services.
public protocol DocumentServicesProviding: AnyObject {
    var documentServices: (any DocumentServices)? { get }
    var localNotifications: (any LocalNotificationService)? { get }
    var webViews: (any WebViewService)? { get }
}

/// Services that take precedence over the platform's, e.g. fakes in tests.
public enum DocumentServicesOverride {
    nonisolated(unsafe) public static var documents: (any DocumentServices)?
    nonisolated(unsafe) public static var notifications: (any LocalNotificationService)?
    nonisolated(unsafe) public static var webViews: (any WebViewService)?
}
