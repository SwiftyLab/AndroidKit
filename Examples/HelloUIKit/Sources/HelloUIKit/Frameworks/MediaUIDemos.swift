import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var mediaUI: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Photo picker", subtitle: "PHPickerViewController: filters, limits, thumbnails") {
                MediaUIPhotoPickerDemoViewController()
            },
            FrameworkDemo(title: "Local notifications", subtitle: "UNUserNotificationCenter: permission, actions, replies") {
                MediaUINotificationsDemoViewController()
            },
            FrameworkDemo(title: "Video player", subtitle: "AVPlayerViewController: speeds, Picture in Picture, routes") {
                MediaUIVideoPlayerDemoViewController()
            },
            FrameworkDemo(title: "Picture in Picture", subtitle: "AVPictureInPictureController: start, stop, start on leaving the app") {
                MediaUIPictureInPictureDemoViewController()
            },
            FrameworkDemo(title: "Audio routes", subtitle: "AVAudioSession: current route, call session, speaker override, changes") {
                MediaUIAudioRouteDemoViewController()
            },
        ]
    }
}

/// A vertical stack in a scroll view with helpers for the media demos' labels and buttons.
class MediaUIDemoBase: UIViewController {
    let stack = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
    }

    func header(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        stack.addArrangedSubview(label)
    }

    @discardableResult func note(_ text: String = "") -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabel
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        stack.addArrangedSubview(button)
        return button
    }
}
