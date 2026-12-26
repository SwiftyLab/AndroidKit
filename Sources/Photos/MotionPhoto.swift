import Foundation

// Android's motion photos: a JPEG (or HEIC) photo with a short MP4 video appended to the file. The photo's XMP
// metadata says so, in Google's Motion Photo format (`Camera:MotionPhoto="1"` and a `Container:Directory` whose
// `MotionPhoto` item gives the video's length) or the older Micro Video one (`MicroVideo="1"` and
// `MicroVideoOffset`, the video's length). Some cameras mark the video's start with `MotionPhoto_Data` instead.
// This reads that metadata from the start of the file, and finds the video in the whole file.

/// What a motion photo's metadata says about its video.
struct _MotionPhotoInfo: Equatable, Sendable {
    /// The video's length in bytes, counted back from the end of the file; nil when the metadata doesn't say.
    var videoLength: Int?
    /// When the still was taken in the video, in seconds; nil when the metadata doesn't say.
    var photoTime: Double?
}

enum _MotionPhoto {
    /// How much of the start of a file holds its XMP metadata (a JPEG's APP1 segments are at most 64 KB each).
    static let headLength = 256 * 1024

    /// The motion photo metadata in the start of a file, or nil when it isn't a motion photo.
    static func info(head: Data) -> _MotionPhotoInfo? {
        guard let xmp = xmpText(in: head) else {
            // No XMP: a camera that only marks the video's start.
            return range(of: Array(samsungMarker), in: head) != nil ? _MotionPhotoInfo() : nil
        }
        let isMotion = value(of: "MotionPhoto", in: xmp) == "1" || value(of: "MicroVideo", in: xmp) == "1"
        guard isMotion else { return nil }
        var info = _MotionPhotoInfo()
        if let length = containerVideoLength(in: xmp) {
            info.videoLength = length
        } else if let offset = value(of: "MicroVideoOffset", in: xmp).flatMap({ Int($0) }), offset > 0 {
            info.videoLength = offset
        }
        if let micros = (value(of: "MotionPhotoPresentationTimestampUs", in: xmp)
                         ?? value(of: "MicroVideoPresentationTimestampUs", in: xmp)).flatMap({ Int64($0) }), micros >= 0 {
            info.photoTime = Double(micros) / 1_000_000
        }
        return info
    }

    /// Where the video is in the whole file: from the metadata's length when it points at an MP4 box, else after
    /// the `MotionPhoto_Data` marker, else at the last MP4 `ftyp` box after the start of the file.
    static func videoRange(in file: Data, info: _MotionPhotoInfo?) -> Range<Int>? {
        let bytes = [UInt8](file)
        let size = bytes.count
        if let length = info?.videoLength, length > 8, length < size {
            let start = size - length
            if isMP4(bytes, at: start) { return start..<size }
        }
        if let marker = lastRange(of: Array(samsungMarker), in: bytes) {
            let start = marker.upperBound
            if start < size, isMP4(bytes, at: start) { return start..<size }
        }
        // The last `ftyp` box whose size field is plausible, past the photo's own boxes (a HEIC photo starts with
        // one at 4).
        let ftyp: [UInt8] = Array("ftyp".utf8)
        var searchEnd = size
        while let found = lastRange(of: ftyp, in: bytes, before: searchEnd) {
            let start = found.lowerBound - 4
            if start > 16, isMP4(bytes, at: start) { return start..<size }
            searchEnd = found.lowerBound
        }
        return nil
    }

    /// The video of a motion photo file, written to `destination`. Whether there was one.
    static func extractVideo(fromFileAt path: String, to destination: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: path) else { return false }
        let head = data.prefix(headLength)
        let info = info(head: Data(head))
        guard info != nil, let range = videoRange(in: data, info: info) else { return false }
        return FileManager.default.createFile(atPath: destination, contents: data.subdata(in: range))
    }

    /// Whether the bytes at `start` begin an MP4 file: a box size, then `ftyp`.
    static func isMP4(_ bytes: [UInt8], at start: Int) -> Bool {
        guard start >= 0, start + 8 <= bytes.count else { return false }
        let boxSize = Int(bytes[start]) << 24 | Int(bytes[start + 1]) << 16 | Int(bytes[start + 2]) << 8 | Int(bytes[start + 3])
        guard boxSize >= 8, boxSize <= 4096 else { return false }
        return bytes[start + 4] == 0x66 && bytes[start + 5] == 0x74 && bytes[start + 6] == 0x79 && bytes[start + 7] == 0x70
    }

    static let samsungMarker = Data("MotionPhoto_Data".utf8)

    // MARK: XMP

    /// The XMP packet's text, from `<x:xmpmeta` to its end, or nil.
    static func xmpText(in head: Data) -> String? {
        let bytes = [UInt8](head)
        guard let start = range(of: Array("<x:xmpmeta".utf8), in: bytes) else { return nil }
        let endTag = Array("</x:xmpmeta>".utf8)
        let end = range(of: endTag, in: bytes, from: start.lowerBound)?.upperBound ?? bytes.count
        return String(decoding: bytes[start.lowerBound..<end], as: UTF8.self)
    }

    /// The value of the first property with this local name (any namespace prefix), written as an attribute
    /// (`GCamera:MotionPhoto="1"`) or an element (`<Camera:MotionPhoto>1</Camera:MotionPhoto>`).
    static func value(of name: String, in xmp: String) -> String? {
        var search = xmp.startIndex
        while let found = xmp.range(of: ":" + name, range: search..<xmp.endIndex) {
            search = found.upperBound
            // A prefix must come right before the colon, and the name must end here.
            guard found.lowerBound > xmp.startIndex, isNameCharacter(xmp[xmp.index(before: found.lowerBound)]) else { continue }
            guard found.upperBound < xmp.endIndex else { break }
            var rest = xmp[found.upperBound...]
            let next = rest.first!
            if next == "=" || next == " " {
                rest = rest.drop(while: { $0 == " " })
                guard rest.first == "=" else { continue }
                rest = rest.dropFirst().drop(while: { $0 == " " })
                guard let quote = rest.first, quote == "\"" || quote == "'" else { continue }
                rest = rest.dropFirst()
                guard let close = rest.firstIndex(of: quote) else { return nil }
                return String(rest[..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if next == ">" {
                // Only an opening tag: the character before the prefix is "<".
                let before = xmp[..<found.lowerBound]
                guard let open = before.lastIndex(of: "<"), !before[open...].contains("/") else { continue }
                rest = rest.dropFirst()
                guard let close = rest.firstIndex(of: "<") else { return nil }
                return String(rest[..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    /// The `Length` of the container item whose `Semantic` is `MotionPhoto`. An item is one tag with its fields as
    /// attributes, or a list item (`rdf:li`) with them as elements.
    static func containerVideoLength(in xmp: String) -> Int? {
        var search = xmp.startIndex
        while let found = xmp.range(of: "Semantic", range: search..<xmp.endIndex) {
            search = found.upperBound
            guard let open = xmp[..<found.lowerBound].range(of: "<", options: .backwards) else { continue }
            let tagEnd = xmp[found.upperBound...].firstIndex(of: ">").map { xmp.index(after: $0) } ?? xmp.endIndex
            var item = String(xmp[open.lowerBound..<tagEnd])
            if !item.contains("Length") {
                // Fields as elements: the list item around this one.
                let start = xmp[..<found.lowerBound].range(of: "<rdf:li", options: .backwards)?.lowerBound ?? open.lowerBound
                let end = xmp[found.upperBound...].range(of: "</rdf:li>")?.upperBound ?? xmp.endIndex
                item = String(xmp[start..<end])
            }
            guard value(of: "Semantic", in: item) == "MotionPhoto" else { continue }
            if let length = value(of: "Length", in: item).flatMap({ Int($0) }), length > 0 { return length }
        }
        return nil
    }

    private static func isNameCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" || c == "-" }

    // MARK: Byte search

    static func range(of needle: [UInt8], in haystack: [UInt8], from start: Int = 0) -> Range<Int>? {
        guard !needle.isEmpty, haystack.count >= needle.count, start <= haystack.count - needle.count else { return nil }
        let first = needle[0]
        var i = start
        while i <= haystack.count - needle.count {
            if haystack[i] == first {
                var j = 1
                while j < needle.count, haystack[i + j] == needle[j] { j += 1 }
                if j == needle.count { return i..<(i + needle.count) }
            }
            i += 1
        }
        return nil
    }

    static func range(of needle: [UInt8], in head: Data) -> Range<Int>? { range(of: needle, in: [UInt8](head)) }

    static func lastRange(of needle: [UInt8], in haystack: [UInt8], before end: Int? = nil) -> Range<Int>? {
        let limit = min(end ?? haystack.count, haystack.count)
        guard !needle.isEmpty, limit >= needle.count else { return nil }
        var i = limit - needle.count
        while i >= 0 {
            var j = 0
            while j < needle.count, haystack[i + j] == needle[j] { j += 1 }
            if j == needle.count { return i..<(i + needle.count) }
            i -= 1
        }
        return nil
    }
}
