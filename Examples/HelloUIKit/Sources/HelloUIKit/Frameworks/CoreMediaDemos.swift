import CoreMedia
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var coreMedia: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Media time", subtitle: "CMTime arithmetic, rounding and ranges") {
                CoreMediaTimeViewController()
            },
            FrameworkDemo(title: "Timebase", subtitle: "A CMTimebase on the host clock, with rate and jumps") {
                CoreMediaTimebaseViewController()
            },
            FrameworkDemo(title: "Sample buffers", subtitle: "Block buffers, sample timing and single samples") {
                CoreMediaSamplesViewController()
            },
            FrameworkDemo(title: "Buffer queue", subtitle: "A presentation-time sorted CMBufferQueue with a trigger") {
                CoreMediaQueueViewController()
            },
            FrameworkDemo(title: "Video formats", subtitle: "Format descriptions from H.264 parameter sets") {
                CoreMediaFormatViewController()
            },
            FrameworkDemo(title: "Sample descriptions", subtitle: "Sound descriptions as file bytes, tags and metadata keys") {
                CoreMediaDescriptionsViewController()
            },
        ]
    }
}

/// A vertical stack in a scroll view, shared by the Core Media screens.
@MainActor private func coreMediaStack(in controller: UIViewController) -> UIStackView {
    controller.view.backgroundColor = .systemBackground
    let scroll = UIScrollView()
    scroll.translatesAutoresizingMaskIntoConstraints = false
    controller.view.addSubview(scroll)
    let stack = UIStackView()
    stack.axis = .vertical
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)
    NSLayoutConstraint.activate([
        scroll.topAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.topAnchor),
        scroll.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
        scroll.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
        scroll.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
        stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
        stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
        stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
        stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16),
    ])
    return stack
}

@MainActor private func coreMediaLabel(_ text: String = "", font: UIFont = .preferredFont(forTextStyle: .body)) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = font
    label.numberOfLines = 0
    return label
}

@MainActor private func coreMediaButton(_ title: String, _ action: @escaping () -> Void) -> UIButton {
    let button = UIButton(type: .system)
    button.setTitle(title, for: .normal)
    button.addAction(UIAction { _ in action() }, for: .touchUpInside)
    return button
}

@MainActor private func coreMediaRow(_ views: [UIView]) -> UIStackView {
    let row = UIStackView(arrangedSubviews: views)
    row.axis = .horizontal
    row.spacing = 12
    row.distribution = .fillEqually
    return row
}

private func coreMediaText(_ time: CMTime) -> String {
    CMTimeCopyDescription(allocator: nil, time: time).map { String(describing: $0) } ?? "?"
}

// MARK: - Media time

/// Two times picked with steppers, and what CMTime makes of them.
final class CoreMediaTimeViewController: UIViewController {
    private var aValue = 3, aScale = 2, bValue = 1001, bScale = 30000
    private let aLabel = coreMediaLabel(), bLabel = coreMediaLabel()
    private let output = coreMediaLabel(font: .monospacedSystemFont(ofSize: 14, weight: .regular))
    private let rounding = UISegmentedControl(items: ["Nearest", "Zero", "Away", "Up", "Down"])

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Media time"
        let stack = coreMediaStack(in: self)
        stack.addArrangedSubview(coreMediaLabel("Time A: value and timescale", font: .preferredFont(forTextStyle: .headline)))
        stack.addArrangedSubview(aLabel)
        stack.addArrangedSubview(coreMediaRow([
            stepper(1, 1000, aValue) { [weak self] in self?.aValue = $0 },
            stepper(1, 600, aScale) { [weak self] in self?.aScale = $0 },
        ]))
        stack.addArrangedSubview(coreMediaLabel("Time B: value and timescale", font: .preferredFont(forTextStyle: .headline)))
        stack.addArrangedSubview(bLabel)
        stack.addArrangedSubview(coreMediaRow([
            stepper(0, 100_000, bValue, step: 1001) { [weak self] in self?.bValue = $0 },
            stepper(1000, 90_000, bScale, step: 1000) { [weak self] in self?.bScale = $0 },
        ]))
        stack.addArrangedSubview(coreMediaLabel("Rounding when converting A to tenths of a second",
                                                font: .preferredFont(forTextStyle: .footnote)))
        rounding.selectedSegmentIndex = 0
        rounding.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(rounding)
        stack.addArrangedSubview(output)
        update()
    }

    private func stepper(_ min: Int, _ max: Int, _ value: Int, step: Int = 1, set: @escaping (Int) -> Void) -> UIStepper {
        let s = UIStepper()
        // The maximum goes first: a minimum above the current maximum (100 by default) is an error.
        s.maximumValue = Double(max)
        s.minimumValue = Double(min)
        s.stepValue = Double(step)
        s.value = Double(value)
        s.addAction(UIAction { [weak self, weak s] _ in
            guard let s else { return }
            set(Int(s.value))
            self?.update()
        }, for: .valueChanged)
        return s
    }

    private func update() {
        let a = CMTime(value: CMTimeValue(aValue), timescale: CMTimeScale(aScale))
        let b = CMTime(value: CMTimeValue(bValue), timescale: CMTimeScale(bScale))
        aLabel.text = "value \(aValue), timescale \(aScale)"
        bLabel.text = "value \(bValue), timescale \(bScale)"
        let methods: [CMTimeRoundingMethod] = [.roundHalfAwayFromZero, .roundTowardZero, .roundAwayFromZero,
                                               .roundTowardPositiveInfinity, .roundTowardNegativeInfinity]
        let range = CMTimeRange(start: b, duration: a)
        let order = CMTimeCompare(a, b)
        let rangeText = CMTimeRangeCopyDescription(allocator: nil, range: range).map { String(describing: $0) } ?? ""
        output.text = """
        A          \(coreMediaText(a))
        B          \(coreMediaText(b))
        A + B      \(coreMediaText(a + b))
        A - B      \(coreMediaText(a - b))
        A × 3      \(coreMediaText(CMTimeMultiply(a, multiplier: 3)))
        A in 1/10  \(coreMediaText(CMTimeConvertScale(a, timescale: 10, method: methods[rounding.selectedSegmentIndex])))
        A is       \(order < 0 ? "earlier than B" : order > 0 ? "later than B" : "the same time as B")
        range      \(rangeText)
        5A folded  \(coreMediaText(CMTimeFoldIntoRange(CMTimeMultiply(a, multiplier: 5), foldRange: range)))
        """
    }
}

// MARK: - Timebase

/// A timebase on the host clock that the screen reads ten times a second.
final class CoreMediaTimebaseViewController: UIViewController {
    private var timebase: CMTimebase?
    private var timer: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []
    private var events: [String] = []
    private let timeLabel = coreMediaLabel(font: .monospacedDigitSystemFont(ofSize: 34, weight: .semibold))
    private let rateLabel = coreMediaLabel()
    private let hostLabel = coreMediaLabel(font: .preferredFont(forTextStyle: .footnote))
    private let eventLabel = coreMediaLabel(font: .preferredFont(forTextStyle: .footnote))
    private let rate = UISlider()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Timebase"
        let stack = coreMediaStack(in: self)
        timeLabel.textAlignment = .center
        stack.addArrangedSubview(timeLabel)
        stack.addArrangedSubview(rateLabel)
        rate.minimumValue = -2
        rate.maximumValue = 4
        rate.value = 1
        rate.addAction(UIAction { [weak self] _ in self?.rateChanged() }, for: .valueChanged)
        stack.addArrangedSubview(rate)
        stack.addArrangedSubview(coreMediaRow([
            coreMediaButton("Pause") { [weak self] in self?.setRate(0) },
            coreMediaButton("Play") { [weak self] in self?.setRate(1) },
            coreMediaButton("To 0") { [weak self] in try? self?.timebase?.setTime(.zero) },
            coreMediaButton("+10 s") { [weak self] in
                guard let tb = self?.timebase else { return }
                try? tb.setTime(tb.time + CMTime(value: 10, timescale: 1))
            },
        ]))
        stack.addArrangedSubview(hostLabel)
        stack.addArrangedSubview(coreMediaLabel("Notifications", font: .preferredFont(forTextStyle: .headline)))
        stack.addArrangedSubview(eventLabel)

        if let tb = try? CMTimebase(sourceClock: .hostTimeClock) {
            timebase = tb
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: CMTimebase.effectiveRateChanged, object: tb, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.log("rate changed to \(String(format: "%.2f", tb.rate))") }
            })
            observers.append(center.addObserver(forName: CMTimebase.timeJumped, object: tb, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.log("time jumped to \(String(format: "%.1f", tb.time.seconds)) s") }
            })
            try? tb.setRate(1)
        }
        // A dispatch timer: a block Timer waits for a RunLoop, which Android's main thread doesn't run.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.1, repeating: 0.1)
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        timer.resume()
        self.timer = timer
        tick()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent {
            timer?.cancel()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
        }
    }

    private func rateChanged() {
        let rounded = (rate.value * 4).rounded() / 4
        try? timebase?.setRate(Float64(rounded))
        tick()
    }

    private func setRate(_ value: Float64) {
        rate.value = Float(value)
        try? timebase?.setRate(value)
        tick()
    }

    private func log(_ text: String) {
        events.insert(text, at: 0)
        events = Array(events.prefix(6))
        eventLabel.text = events.joined(separator: "\n")
    }

    private func tick() {
        guard let tb = timebase else {
            timeLabel.text = "No timebase"
            return
        }
        let t = tb.time.seconds
        let whole = Int(abs(t))
        let tenths = Int(abs(t) * 10) % 10
        timeLabel.text = String(format: "%@%02d:%02d.%d", t < 0 ? "-" : "", whole / 60, whole % 60, tenths)
        rateLabel.text = String(format: "Rate %.2f×", tb.rate)
        hostLabel.text = String(format: "Host clock: %.1f s since boot", CMClock.hostTimeClock.time.seconds)
    }
}

// MARK: - Sample buffers

/// A sample buffer of five fixed-size samples over one block buffer, split and inspected.
final class CoreMediaSamplesViewController: UIViewController {
    private let output = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))
    private let picker = UISegmentedControl(items: ["Whole", "Samples 1–2", "Each", "Retimed"])
    private var buffer: CMSampleBuffer?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sample buffers"
        let stack = coreMediaStack(in: self)
        stack.addArrangedSubview(coreMediaLabel(
            "Five 4-byte samples at 25 frames a second, starting at 2 s, in a block buffer made of two memory blocks."))
        picker.selectedSegmentIndex = 0
        picker.addAction(UIAction { [weak self] _ in self?.show() }, for: .valueChanged)
        stack.addArrangedSubview(picker)
        stack.addArrangedSubview(output)
        do {
            buffer = try makeBuffer()
        } catch {
            output.text = "Could not make the buffer: \(error)"
        }
        show()
    }

    private func makeBuffer() throws -> CMSampleBuffer {
        let data = try CMBlockBuffer(length: 12, flags: .assureMemoryNow)
        try data.append(length: 8, flags: .assureMemoryNow)
        let bytes = (0..<20).map { UInt8($0 * 3) }
        try bytes.withUnsafeBytes { try data.replaceDataBytes(with: $0) }
        let format = try CMFormatDescription(mediaType: .muxed, mediaSubType: .mpeg2Transport)
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 25),
                                        presentationTimeStamp: CMTime(value: 50, timescale: 25), decodeTimeStamp: .invalid)
        let sample = try CMSampleBuffer(dataBuffer: data, formatDescription: format, numSamples: 5,
                                        sampleTimings: [timing], sampleSizes: [4])
        sample.attachments["origin"] = .shouldPropagate("demo")
        return sample
    }

    private func describe(_ sb: CMSampleBuffer) -> String {
        var lines = [
            "samples \(sb.numSamples), \(sb.totalSampleSize) bytes",
            "pts \(coreMediaText(sb.presentationTimeStamp))",
            "duration \(coreMediaText(sb.duration))",
        ]
        if let data = sb.dataBuffer {
            let hex = ((try? data.dataBytes()) ?? Data()).map { String(format: "%02x", $0) }.joined(separator: " ")
            lines.append("data \(data.dataLength) bytes, \(data.isContiguous ? "contiguous" : "in pieces")")
            lines.append("  \(hex)")
        }
        if let origin = sb.attachments["origin"] {
            lines.append("attachment origin = \(origin.value)")
        }
        return lines.joined(separator: "\n")
    }

    private func show() {
        guard let sb = buffer else { return }
        do {
            switch picker.selectedSegmentIndex {
            case 1:
                output.text = describe(try CMSampleBuffer(copying: sb, forRange: 1..<3))
            case 2:
                output.text = try sb.singleSampleBuffers().enumerated()
                    .map { "Sample \($0.offset)\n" + describe($0.element) }
                    .joined(separator: "\n\n")
            case 3:
                let slower = try sb.sampleTimingInfos().map {
                    CMSampleTimingInfo(duration: CMTimeMultiply($0.duration, multiplier: 2),
                                       presentationTimeStamp: CMTimeMultiply($0.presentationTimeStamp, multiplier: 2),
                                       decodeTimeStamp: .invalid)
                }
                output.text = "Twice as long:\n" + describe(try CMSampleBuffer(copying: sb, withNewTiming: slower))
            default:
                output.text = describe(sb)
            }
        } catch {
            output.text = "Failed: \(error)"
        }
    }
}

// MARK: - Buffer queue

/// Buffers enqueued out of order come out in presentation order; a trigger fires at half a second queued.
final class CoreMediaQueueViewController: UIViewController {
    private var queue: CMBufferQueue?
    private var trigger: CMBufferQueue.TriggerToken?
    private var enqueued: Int64 = 0
    private var log: [String] = []
    private let state = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))
    private let events = coreMediaLabel(font: .preferredFont(forTextStyle: .footnote))

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Buffer queue"
        let stack = coreMediaStack(in: self)
        stack.addArrangedSubview(coreMediaLabel("Each buffer lasts 0.1 s. Enqueue adds one at a shuffled time."))
        stack.addArrangedSubview(coreMediaRow([
            coreMediaButton("Enqueue") { [weak self] in self?.enqueue() },
            coreMediaButton("Dequeue") { [weak self] in self?.dequeue() },
            coreMediaButton("Reset") { [weak self] in
                try? self?.queue?.reset()
                self?.enqueued = 0
                self?.update()
            },
        ]))
        stack.addArrangedSubview(state)
        stack.addArrangedSubview(coreMediaLabel("Trigger events", font: .preferredFont(forTextStyle: .headline)))
        stack.addArrangedSubview(events)
        do {
            let q = try CMBufferQueue(capacity: 0, handlers: .outputPTSSortedSampleBuffers)
            queue = q
            let half = CMTime(value: 5, timescale: 10)
            trigger = try q.installTrigger(condition: .whenDurationBecomesGreaterThanOrEqualTo(half)) { [weak self] _ in
                MainActor.assumeIsolated { self?.note("0.5 s or more is now queued") }
            }
        } catch {
            state.text = "Could not make the queue: \(error)"
        }
        update()
    }

    private func note(_ text: String) {
        log.insert(text, at: 0)
        events.text = log.prefix(5).joined(separator: "\n")
    }

    private func enqueue() {
        guard let queue else { return }
        // A fixed shuffle of each group of four times.
        let order: [Int64] = [2, 0, 3, 1]
        let pts = (enqueued / 4) * 4 + order[Int(enqueued % 4)]
        enqueued += 1
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 10),
                                        presentationTimeStamp: CMTime(value: pts, timescale: 10), decodeTimeStamp: .invalid)
        do {
            let sample = try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 1,
                                            sampleTimings: [timing], sampleSizes: [])
            try queue.enqueue(sample)
        } catch {
            note("Enqueue failed: \(error)")
        }
        update()
    }

    private func dequeue() {
        if let sample = queue?.dequeue() as? CMSampleBuffer {
            note("Dequeued the buffer at \(String(format: "%.1f", sample.presentationTimeStamp.seconds)) s")
        }
        update()
    }

    private func update() {
        guard let queue else { return }
        let times = queue.buffers.compactMap { ($0 as? CMSampleBuffer)?.presentationTimeStamp.seconds }
            .map { String(format: "%.1f", $0) }
        let holds = trigger.map { queue.testTrigger($0) } ?? false
        state.text = """
        buffers    \(queue.bufferCount)
        order      \(times.isEmpty ? "empty" : times.joined(separator: ", "))
        duration   \(coreMediaText(queue.duration))
        first PTS  \(coreMediaText(queue.minPresentationTimeStamp))
        end PTS    \(coreMediaText(queue.endPresentationTimeStamp))
        trigger    \(holds ? "condition holds" : "condition does not hold")
        """
    }
}

// MARK: - Video formats

/// Builds H.264 sequence parameter sets for a few picture sizes and reads them back as format descriptions.
final class CoreMediaFormatViewController: UIViewController {
    private let sizes: [(String, Int, Int)] = [("480p", 640, 480), ("720p", 1280, 720), ("1080p", 1920, 1080), ("4K", 3840, 2160)]
    private let picker = UISegmentedControl(items: ["480p", "720p", "1080p", "4K"])
    private let aspect = UISwitch()
    private let output = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Video formats"
        let stack = coreMediaStack(in: self)
        stack.addArrangedSubview(coreMediaLabel("The coded size below is read from the sequence parameter set, not passed in."))
        picker.selectedSegmentIndex = 2
        picker.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(picker)
        aspect.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(coreMediaRow([coreMediaLabel("Wide 4:3 pixels"), aspect]))
        stack.addArrangedSubview(output)
        update()
    }

    /// A baseline-profile sequence parameter set for a picture of the given size.
    private func sequenceParameterSet(width: Int, height: Int) -> Data {
        var bits: [Bool] = []
        func put(_ value: Int, _ count: Int) {
            for i in (0..<count).reversed() { bits.append((value >> i) & 1 == 1) }
        }
        func ue(_ value: Int) {
            let v = value + 1
            let length = Int.bitWidth - v.leadingZeroBitCount
            put(0, length - 1)
            put(v, length)
        }
        let mbWidth = (width + 15) / 16, mbHeight = (height + 15) / 16
        put(66, 8); put(0xc0, 8); put(40, 8)        // profile, constraints, level
        ue(0); ue(0); ue(2); ue(1); put(0, 1)       // ids, frame numbers, picture order, references
        ue(mbWidth - 1); ue(mbHeight - 1)           // size in macroblocks
        put(1, 1); put(1, 1)                        // progressive frames, 8×8 inference
        let cropRight = (mbWidth * 16 - width) / 2, cropBottom = (mbHeight * 16 - height) / 2
        if cropRight > 0 || cropBottom > 0 {
            put(1, 1); ue(0); ue(cropRight); ue(0); ue(cropBottom)
        } else {
            put(0, 1)
        }
        put(0, 1); put(1, 1)                        // no VUI, stop bit
        while bits.count % 8 != 0 { bits.append(false) }
        var bytes: [UInt8] = [0x67]
        for i in stride(from: 0, to: bits.count, by: 8) {
            bytes.append(bits[i..<i + 8].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) })
        }
        return Data(bytes)
    }

    private func update() {
        let (name, width, height) = sizes[picker.selectedSegmentIndex]
        let sps = sequenceParameterSet(width: width, height: height)
        let pps = Data([0x68, 0xce, 0x38, 0x80])
        do {
            let parsed = try CMFormatDescription(h264ParameterSets: [sps, pps])
            var format = parsed
            if aspect.isOn {
                var ext = parsed.extensions
                ext[.pixelAspectRatio] = .pixelAspectRatio(horizontalSpacing: 4, verticalSpacing: 3)
                format = try CMFormatDescription(videoCodecType: .h264, width: Int(parsed.dimensions.width),
                                                 height: Int(parsed.dimensions.height), extensions: ext)
            }
            let shown = format.presentationDimensions(usePixelAspectRatio: true, useCleanAperture: true)
            let keys = format.extensions.map { String(describing: $0.key) }.sorted()
            output.text = """
            \(name) SPS  \(sps.map { String(format: "%02x", $0) }.joined(separator: " "))
            media      \(format.mediaType) / \(format.mediaSubType)
            coded      \(parsed.dimensions.width) × \(parsed.dimensions.height)
            shown      \(Int(shown.width.rounded())) × \(Int(shown.height.rounded()))
            NAL size   \(parsed.nalUnitHeaderLength ?? 0) bytes
            sets       \(parsed.parameterSets.count)
            extensions
              \(keys.joined(separator: "\n  "))
            """
        } catch {
            output.text = "Not a valid parameter set: \(error)"
        }
    }
}

// MARK: - Sample descriptions

/// An audio format written as the sample description a movie or MP4 file stores, read back, plus a tagged
/// stereo pair and a metadata identifier typed in.
final class CoreMediaDescriptionsViewController: UIViewController, UITextFieldDelegate {
    private let format = UISegmentedControl(items: ["16-bit stereo", "Float mono", "AAC"])
    private let flavor = UISegmentedControl(items: ["QuickTime", "QuickTime v2", "ISO"])
    private let bytesLabel = coreMediaLabel(font: .monospacedSystemFont(ofSize: 12, weight: .regular))
    private let backLabel = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))
    private let tagsLabel = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))
    private let identifierField = UITextField()
    private let identifierLabel = coreMediaLabel(font: .monospacedSystemFont(ofSize: 13, weight: .regular))

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sample descriptions"
        let stack = coreMediaStack(in: self)
        stack.addArrangedSubview(coreMediaLabel("Audio format and file flavour", font: .preferredFont(forTextStyle: .headline)))
        for control in [format, flavor] {
            control.selectedSegmentIndex = 0
            control.addAction(UIAction { [weak self] _ in self?.updateDescription() }, for: .valueChanged)
            stack.addArrangedSubview(control)
        }
        stack.addArrangedSubview(bytesLabel)
        stack.addArrangedSubview(backLabel)
        stack.addArrangedSubview(coreMediaLabel("A tagged stereo pair", font: .preferredFont(forTextStyle: .headline)))
        stack.addArrangedSubview(tagsLabel)
        stack.addArrangedSubview(coreMediaLabel("Metadata identifier (key space/key)", font: .preferredFont(forTextStyle: .headline)))
        identifierField.borderStyle = .roundedRect
        identifierField.text = "mdta/com.example.title"
        identifierField.autocapitalizationType = .none
        identifierField.delegate = self
        identifierField.addAction(UIAction { [weak self] _ in self?.updateIdentifier() }, for: .editingChanged)
        stack.addArrangedSubview(identifierField)
        stack.addArrangedSubview(identifierLabel)
        updateDescription()
        updateTags()
        updateIdentifier()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    private func updateDescription() {
        let formats = [
            AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
                                        mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
                                        mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0),
            AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM,
                                        mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
                                        mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0),
            AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
                                        mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0),
        ]
        let flavors: [CMSoundDescriptionFlavor?] = [nil, .quickTimeMovieV2, .isoFamily]
        var asbd = formats[format.selectedSegmentIndex]
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                       extensions: nil, formatDescriptionOut: &description)
        guard let description else { return }
        var block: CMBlockBuffer?
        let flavor = flavors[self.flavor.selectedSegmentIndex]
        let status = CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(
            allocator: nil, audioFormatDescription: description, flavor: flavor, blockBufferOut: &block)
        guard status == noErr, let block else {
            bytesLabel.text = "This flavour can't describe the format (status \(status))."
            backLabel.text = ""
            return
        }
        var bytes = [UInt8](repeating: 0, count: CMBlockBufferGetDataLength(block))
        _ = bytes.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
        bytesLabel.text = stride(from: 0, to: bytes.count, by: 16).map { start in
            bytes[start..<min(start + 16, bytes.count)].map { String(format: "%02x", $0) }.joined(separator: " ")
        }.joined(separator: "\n")
        var back: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionBlockBuffer(
            allocator: nil, bigEndianSoundDescriptionBlockBuffer: block, flavor: flavor, formatDescriptionOut: &back)
        guard let read = back.flatMap({ CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }) else { return }
        let legacy = CMDoesBigEndianSoundDescriptionRequireLegacyCBRSampleTableLayout(block, flavor: flavor)
        backLabel.text = """
        \(bytes.count) bytes, read back as:
        rate \(Int(read.mSampleRate)), channels \(read.mChannelsPerFrame), bits \(read.mBitsPerChannel)
        flags \(read.mFormatFlags), frames per packet \(read.mFramesPerPacket)
        legacy sample tables: \(legacy ? "yes" : "no")
        """
    }

    private func updateTags() {
        let left: [CMTag] = [CMTag.mediaType(.video), CMTag.videoLayerID(0), CMTag.stereoView(.leftEye)]
        let right: [CMTag] = [CMTag.mediaType(.video), CMTag.videoLayerID(1), CMTag.stereoView(.rightEye)]
        tagsLabel.text = [left, right].map { tags in
            let layer = tags.firstValue(matchingCategory: .videoLayerID).map(String.init) ?? "?"
            let eye = tags.firstValue(matchingCategory: .stereoView) == .leftEye ? "left" : "right"
            return "layer \(layer), \(eye) eye: \(tags.map(\.description).joined(separator: " "))"
        }.joined(separator: "\n")
    }

    private func updateIdentifier() {
        let identifier = (identifierField.text ?? "") as CFString
        var space: CFString?
        var key: CFTypeRef?
        let spaceStatus = CMMetadataCreateKeySpaceFromIdentifier(allocator: nil, identifier: identifier, keySpaceOut: &space)
        let keyStatus = CMMetadataCreateKeyFromIdentifier(allocator: nil, identifier: identifier, keyOut: &key)
        guard spaceStatus == noErr, keyStatus == noErr, let space, let key else {
            identifierLabel.text = "Not an identifier (status \(spaceStatus == noErr ? keyStatus : spaceStatus))"
            return
        }
        identifierLabel.text = "key space \(space)\nkey \(key)"
    }
}
