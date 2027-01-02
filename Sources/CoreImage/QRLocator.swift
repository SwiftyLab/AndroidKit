// Finds QR codes in an image for CIDetector: binarizes it (a threshold per 8×8 block from its neighborhood, else
// one for the whole image), looks for the three finder patterns' 1:1:3:1:1 runs across and down, estimates the
// symbol's size, finds the alignment pattern, and samples the modules through the perspective the four points give.
import Foundation

enum QRLocator {
    /// A QR code found in an image: its symbol and its corners in pixels (origin at the top left), the top left one
    /// being the corner of the finder pattern opposite the other two.
    struct Found {
        var symbol: QRCode.Decoded
        var topLeft: (x: Double, y: Double)
        var topRight: (x: Double, y: Double)
        var bottomLeft: (x: Double, y: Double)
        var bottomRight: (x: Double, y: Double)
    }

    /// The QR codes in a grayscale image (`luminance`, row by row from the top), at most `maximumCount`.
    static func find(luminance: [UInt8], width: Int, height: Int, maximumCount: Int = 16) -> [Found] {
        guard width >= 21, height >= 21, luminance.count >= width * height else { return [] }
        let local = BinaryImage(hybrid: luminance, width: width, height: height)
        var found = find(in: local, maximumCount: maximumCount)
        if found.isEmpty {
            let global = BinaryImage(global: luminance, width: width, height: height)
            found = find(in: global, maximumCount: maximumCount)
        }
        return found
    }

    static func find(in image: BinaryImage, maximumCount: Int) -> [Found] {
        var finder = FinderPatternFinder(image: image)
        var candidates = finder.find()
        var found: [Found] = []
        while candidates.count >= 3, found.count < maximumCount {
            guard let (code, used) = bestCode(in: candidates, image: image) else { break }
            found.append(code)
            candidates.removeAll { candidate in used.contains { $0.x == candidate.x && $0.y == candidate.y } }
        }
        return found
    }

    /// The first set of three patterns that reads as a code, tried in order of how well they fit together.
    private static func bestCode(in candidates: [FinderPattern], image: BinaryImage) -> (Found, [FinderPattern])? {
        let pool = Array(candidates.sorted { $0.count > $1.count }.prefix(12))
        var triples: [(score: Double, patterns: [FinderPattern])] = []
        for i in 0..<pool.count {
            for j in (i + 1)..<max(i + 1, pool.count) {
                for k in (j + 1)..<max(j + 1, pool.count) {
                    let patterns = [pool[i], pool[j], pool[k]]
                    let sizes = patterns.map(\.moduleSize)
                    guard let smallest = sizes.min(), let largest = sizes.max(), largest <= smallest * 1.5 else { continue }
                    var sides = [distance(pool[i], pool[j]), distance(pool[j], pool[k]), distance(pool[i], pool[k])].sorted()
                    let hypotenuse = sides.removeLast()
                    guard sides[0] > smallest * 8, sides[1] <= sides[0] * 1.6 else { continue }
                    let rightAngle = abs(hypotenuse * hypotenuse - (sides[0] * sides[0] + sides[1] * sides[1])) / (hypotenuse * hypotenuse)
                    guard rightAngle < 0.35 else { continue }
                    triples.append((rightAngle + (largest - smallest) / largest, patterns))
                }
            }
        }
        for triple in triples.sorted(by: { $0.score < $1.score }) {
            if let code = read(triple.patterns, image: image) { return (code, triple.patterns) }
        }
        return nil
    }

    static func distance(_ a: FinderPattern, _ b: FinderPattern) -> Double {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    /// Reads the code three finder patterns mark.
    private static func read(_ patterns: [FinderPattern], image: BinaryImage) -> Found? {
        // The top left pattern is opposite the longest side; the other two go by the turn they make.
        let ab = distance(patterns[0], patterns[1]), bc = distance(patterns[1], patterns[2]), ac = distance(patterns[0], patterns[2])
        var a: FinderPattern, b: FinderPattern, c: FinderPattern
        if bc >= ab, bc >= ac { (b, a, c) = (patterns[0], patterns[1], patterns[2]) }
        else if ac >= bc, ac >= ab { (b, a, c) = (patterns[1], patterns[0], patterns[2]) }
        else { (b, a, c) = (patterns[2], patterns[0], patterns[1]) }
        if (c.x - b.x) * (a.y - b.y) - (c.y - b.y) * (a.x - b.x) < 0 { swap(&a, &c) }
        let topLeft = b, topRight = c, bottomLeft = a

        let moduleSize = (topLeft.moduleSize + topRight.moduleSize + bottomLeft.moduleSize) / 3
        guard moduleSize >= 1 else { return nil }
        let across = (distance(topLeft, topRight) / moduleSize).rounded(), down = (distance(topLeft, bottomLeft) / moduleSize).rounded()
        var dimension = Int((across + down) / 2) + 7
        var sizes: [Int]
        switch dimension & 3 {
        case 0: dimension += 1; sizes = [dimension]
        case 2: dimension -= 1; sizes = [dimension]
        case 3: sizes = [dimension - 2, dimension + 2]
        default: sizes = [dimension]
        }
        sizes = sizes.flatMap { [$0, $0 + 4, $0 - 4] }.filter { $0 >= 21 && $0 <= 177 }
        var tried = Set<Int>()
        var index = 0
        while index < sizes.count {
            let size = sizes[index]
            index += 1
            guard tried.insert(size).inserted else { continue }
            for useAlignment in [true, false] {
                guard let transform = transform(size: size, topLeft: topLeft, topRight: topRight, bottomLeft: bottomLeft,
                                                moduleSize: moduleSize, image: image, useAlignment: useAlignment) else { continue }
                let modules = sample(image, size: size, transform: transform)
                func dark(_ x: Int, _ y: Int) -> Bool { modules[y * size + x] }
                if let symbol = QRCode.decode(size: size, dark: dark) {
                    return Found(symbol: symbol, topLeft: transform.apply(0, 0), topRight: transform.apply(Double(size), 0),
                                 bottomLeft: transform.apply(0, Double(size)), bottomRight: transform.apply(Double(size), Double(size)))
                }
                // Versions 7 and up say their version: a size estimated wrong can be put right.
                if let version = QRCode.readVersion(size: size, dark: dark), version * 4 + 17 != size, !tried.contains(version * 4 + 17) {
                    sizes.insert(version * 4 + 17, at: index)
                }
            }
        }
        return nil
    }

    /// The perspective from module coordinates to the image, from the finder patterns and, for version 2 and up,
    /// the alignment pattern nearest the bottom right corner.
    private static func transform(size: Int, topLeft: FinderPattern, topRight: FinderPattern, bottomLeft: FinderPattern,
                                  moduleSize: Double, image: BinaryImage, useAlignment: Bool) -> Perspective? {
        let d = Double(size)
        var bottomRight = (x: topRight.x - topLeft.x + bottomLeft.x, y: topRight.y - topLeft.y + bottomLeft.y)
        var source = (x: d - 3.5, y: d - 3.5)
        if useAlignment, size > 21 {
            let between = d - 7
            let correction = 1 - 3 / between
            let estimate = (x: topLeft.x + correction * (bottomRight.x - topLeft.x), y: topLeft.y + correction * (bottomRight.y - topLeft.y))
            var located: (x: Double, y: Double)?
            for allowance in [4.0, 8.0, 16.0] where located == nil {
                located = AlignmentFinder.find(in: image, near: estimate, radius: allowance * moduleSize, moduleSize: moduleSize)
            }
            guard let located else { return nil }
            bottomRight = located
            source = (x: d - 6.5, y: d - 6.5)
        } else if useAlignment {
            return nil
        }
        return Perspective(from: [(3.5, 3.5), (d - 3.5, 3.5), source, (3.5, d - 3.5)],
                           to: [(topLeft.x, topLeft.y), (topRight.x, topRight.y), bottomRight, (bottomLeft.x, bottomLeft.y)])
    }

    private static func sample(_ image: BinaryImage, size: Int, transform: Perspective) -> [Bool] {
        var modules = [Bool](repeating: false, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let point = transform.apply(Double(x) + 0.5, Double(y) + 0.5)
                let px = Int(point.x.rounded(.down)), py = Int(point.y.rounded(.down))
                modules[y * size + x] = image.dark(min(max(px, 0), image.width - 1), min(max(py, 0), image.height - 1))
            }
        }
        return modules
    }
}

// MARK: Binarizing

/// An image of dark and light pixels.
struct BinaryImage {
    let width: Int, height: Int
    var bits: [Bool]

    func dark(_ x: Int, _ y: Int) -> Bool { bits[y * width + x] }

    /// One threshold for the whole image, between the histogram's two peaks (Otsu's method).
    init(global luminance: [UInt8], width: Int, height: Int) {
        self.width = width
        self.height = height
        var histogram = [Int](repeating: 0, count: 256)
        for value in luminance.prefix(width * height) { histogram[Int(value)] += 1 }
        let total = Double(width * height)
        let sum = histogram.enumerated().reduce(0.0) { $0 + Double($1.offset * $1.element) }
        var below = 0.0, belowSum = 0.0, bestVariance = -1.0, threshold = 127
        for t in 0..<256 {
            below += Double(histogram[t])
            guard below > 0, below < total else { continue }
            belowSum += Double(t * histogram[t])
            let meanBelow = belowSum / below, meanAbove = (sum - belowSum) / (total - below)
            let variance = below * (total - below) * (meanBelow - meanAbove) * (meanBelow - meanAbove)
            if variance > bestVariance { bestVariance = variance; threshold = t }
        }
        bits = luminance.prefix(width * height).map { Int($0) <= threshold }
    }

    /// A threshold per 8×8 block: the mean of the 5×5 blocks around it, where a flat block takes its neighbors'.
    init(hybrid luminance: [UInt8], width: Int, height: Int) {
        self.width = width
        self.height = height
        let block = 8
        let columns = (width + block - 1) / block, rows = (height + block - 1) / block
        var black = [Int](repeating: 0, count: columns * rows)
        for by in 0..<rows {
            for bx in 0..<columns {
                var sum = 0, low = 255, high = 0, count = 0
                for y in (by * block)..<min(height, by * block + block) {
                    for x in (bx * block)..<min(width, bx * block + block) {
                        let value = Int(luminance[y * width + x])
                        sum += value
                        count += 1
                        low = min(low, value)
                        high = max(high, value)
                    }
                }
                var average = sum / max(1, count)
                if high - low <= 24 {
                    // A flat block is light unless its neighbors say there's dark around it.
                    average = low / 2
                    if by > 0, bx > 0 {
                        let neighbors = (black[(by - 1) * columns + bx] + 2 * black[by * columns + bx - 1] + black[(by - 1) * columns + bx - 1]) / 4
                        if low < neighbors { average = neighbors }
                    }
                }
                black[by * columns + bx] = average
            }
        }
        var bits = [Bool](repeating: false, count: width * height)
        for by in 0..<rows {
            for bx in 0..<columns {
                var sum = 0, count = 0
                for ny in max(0, by - 2)...min(rows - 1, by + 2) {
                    for nx in max(0, bx - 2)...min(columns - 1, bx + 2) {
                        sum += black[ny * columns + nx]
                        count += 1
                    }
                }
                let threshold = sum / count
                for y in (by * block)..<min(height, by * block + block) {
                    for x in (bx * block)..<min(width, bx * block + block) {
                        bits[y * width + x] = Int(luminance[y * width + x]) <= threshold
                    }
                }
            }
        }
        self.bits = bits
    }
}

// MARK: Finder patterns

struct FinderPattern {
    var x: Double, y: Double
    var moduleSize: Double
    var count: Int
}

struct FinderPatternFinder {
    let image: BinaryImage
    private var centers: [FinderPattern] = []

    init(image: BinaryImage) { self.image = image }

    /// The finder patterns, merged where several rows saw the same one.
    mutating func find() -> [FinderPattern] {
        let skip = max(1, image.height / 400)
        var y = skip - 1
        while y < image.height {
            var counts = [0, 0, 0, 0, 0]
            var state = 0
            var x = 0
            while x < image.width {
                if image.dark(x, y) {
                    if state & 1 == 1 { state += 1 }
                    counts[state] += 1
                } else if state & 1 == 0 {
                    if state == 4 {
                        if Self.isFinderRatio(counts), confirm(counts, row: y, end: x) {
                            counts = [0, 0, 0, 0, 0]
                            state = 0
                        } else {
                            counts = [counts[2], counts[3], counts[4], 1, 0]
                            state = 3
                        }
                    } else {
                        state += 1
                        counts[state] += 1
                    }
                } else {
                    counts[state] += 1
                }
                x += 1
            }
            if Self.isFinderRatio(counts) { _ = confirm(counts, row: y, end: image.width) }
            y += skip
        }
        return centers
    }

    static func isFinderRatio(_ counts: [Int]) -> Bool {
        let total = counts.reduce(0, +)
        guard total >= 7, !counts.contains(0) else { return false }
        let module = Double(total) / 7, variance = module / 2
        return abs(module - Double(counts[0])) < variance && abs(module - Double(counts[1])) < variance
            && abs(3 * module - Double(counts[2])) < 3 * variance
            && abs(module - Double(counts[3])) < variance && abs(module - Double(counts[4])) < variance
    }

    static func center(_ counts: [Int], end: Int) -> Double {
        Double(end - counts[4] - counts[3]) - Double(counts[2]) / 2
    }

    /// Checks a row's candidate down and across its center, and keeps it.
    private mutating func confirm(_ counts: [Int], row: Int, end: Int) -> Bool {
        let total = counts.reduce(0, +)
        let guessX = Int(Self.center(counts, end: end))
        guard guessX >= 0, guessX < image.width,
              let y = crossCheck(along: .vertical, fixed: guessX, start: row, maxCount: counts[2], originalTotal: total),
              let (x, across) = crossCheckWithTotal(along: .horizontal, fixed: Int(y), start: guessX, maxCount: counts[2], originalTotal: total)
        else { return false }
        let moduleSize = Double(across) / 7
        if let index = centers.firstIndex(where: { abs(y - $0.y) <= moduleSize && abs(x - $0.x) <= moduleSize
            && (abs(moduleSize - $0.moduleSize) <= 1 || abs(moduleSize - $0.moduleSize) <= $0.moduleSize) }) {
            let old = centers[index], n = Double(old.count)
            centers[index] = FinderPattern(x: (old.x * n + x) / (n + 1), y: (old.y * n + y) / (n + 1),
                                           moduleSize: (old.moduleSize * n + moduleSize) / (n + 1), count: old.count + 1)
        } else {
            centers.append(FinderPattern(x: x, y: y, moduleSize: moduleSize, count: 1))
        }
        return true
    }

    enum Axis { case horizontal, vertical }

    private func crossCheck(along axis: Axis, fixed: Int, start: Int, maxCount: Int, originalTotal: Int) -> Double? {
        crossCheckWithTotal(along: axis, fixed: fixed, start: start, maxCount: maxCount, originalTotal: originalTotal)?.0
    }

    /// The center of a 1:1:3:1:1 run through `start` along `axis` (with `fixed` the other coordinate), and the
    /// run's length.
    private func crossCheckWithTotal(along axis: Axis, fixed: Int, start: Int, maxCount: Int, originalTotal: Int) -> (Double, Int)? {
        let limit = axis == .vertical ? image.height : image.width
        guard fixed >= 0, fixed < (axis == .vertical ? image.width : image.height) else { return nil }
        func dark(_ i: Int) -> Bool { axis == .vertical ? image.dark(fixed, i) : image.dark(i, fixed) }
        var counts = [0, 0, 0, 0, 0]
        var i = start
        while i >= 0, dark(i) { counts[2] += 1; i -= 1 }
        guard i >= 0 else { return nil }
        while i >= 0, !dark(i), counts[1] <= maxCount { counts[1] += 1; i -= 1 }
        guard i >= 0, counts[1] <= maxCount else { return nil }
        while i >= 0, dark(i), counts[0] <= maxCount { counts[0] += 1; i -= 1 }
        guard counts[0] <= maxCount else { return nil }
        i = start + 1
        while i < limit, dark(i) { counts[2] += 1; i += 1 }
        guard i < limit else { return nil }
        while i < limit, !dark(i), counts[3] < maxCount { counts[3] += 1; i += 1 }
        guard i < limit, counts[3] < maxCount else { return nil }
        while i < limit, dark(i), counts[4] < maxCount { counts[4] += 1; i += 1 }
        guard counts[4] < maxCount else { return nil }
        let total = counts.reduce(0, +)
        guard 5 * abs(total - originalTotal) < 2 * originalTotal, Self.isFinderRatio(counts) else { return nil }
        return (Self.center(counts, end: i), total)
    }
}

// MARK: Alignment pattern

enum AlignmentFinder {
    /// The center of a 1:1:1 light-dark-light run, across and down, within `radius` of `near`; the one nearest it.
    static func find(in image: BinaryImage, near: (x: Double, y: Double), radius: Double, moduleSize: Double) -> (x: Double, y: Double)? {
        let x0 = max(0, Int(near.x - radius)), x1 = min(image.width - 1, Int(near.x + radius))
        let y0 = max(0, Int(near.y - radius)), y1 = min(image.height - 1, Int(near.y + radius))
        guard x1 - x0 >= Int(moduleSize * 3), y1 - y0 >= Int(moduleSize * 3) else { return nil }
        var best: (x: Double, y: Double)?
        var bestDistance = Double.infinity
        func fits(_ count: Int) -> Bool { abs(Double(count) - moduleSize) < moduleSize * 0.6 }
        for y in y0...y1 {
            var counts = [0, 0, 0]
            var state = 0
            var x = x0
            // Start inside a light run.
            while x <= x1, image.dark(x, y) { x += 1 }
            while x <= x1 {
                let dark = image.dark(x, y)
                if dark == (state == 1) {
                    counts[state] += 1
                } else if state < 2 {
                    state += 1
                    counts[state] += 1
                } else {
                    // A light-dark-light run ended: is its dark part a module, between modules of light?
                    if fits(counts[0]), fits(counts[1]), fits(counts[2]) {
                        let cx = Double(x - counts[2]) - Double(counts[1]) / 2
                        if let cy = vertical(image, x: Int(cx), y: y, moduleSize: moduleSize, fits: fits) {
                            let d = (cx - near.x) * (cx - near.x) + (cy - near.y) * (cy - near.y)
                            if d < bestDistance { bestDistance = d; best = (cx, cy) }
                        }
                    }
                    counts = [counts[2], 1, 0]
                    state = 1
                }
                x += 1
            }
        }
        return best
    }

    private static func vertical(_ image: BinaryImage, x: Int, y: Int, moduleSize: Double, fits: (Int) -> Bool) -> Double? {
        guard x >= 0, x < image.width, image.dark(x, y) else { return nil }
        let maxCount = Int(moduleSize * 2) + 1
        var up = y, down = y
        while up - 1 >= 0, image.dark(x, up - 1), y - up < maxCount { up -= 1 }
        while down + 1 < image.height, image.dark(x, down + 1), down - y < maxCount { down += 1 }
        let darkRun = down - up + 1
        var above = 0, below = 0
        var i = up - 1
        while i >= 0, !image.dark(x, i), above <= maxCount { above += 1; i -= 1 }
        i = down + 1
        while i < image.height, !image.dark(x, i), below <= maxCount { below += 1; i += 1 }
        guard fits(darkRun), fits(above), fits(below) else { return nil }
        return Double(up) + Double(darkRun) / 2
    }
}

// MARK: Perspective

/// The projective map that takes four points to four others.
struct Perspective {
    private var h: [Double]

    init?(from source: [(Double, Double)], to destination: [(Double, Double)]) {
        // Solve for h0...h7 with h8 = 1: x' = (h0 x + h1 y + h2) / (h6 x + h7 y + 1), y' likewise with h3...h5.
        var a = [[Double]](repeating: [Double](repeating: 0, count: 9), count: 8)
        for i in 0..<4 {
            let (x, y) = source[i], (u, v) = destination[i]
            a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u]
            a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v]
        }
        for column in 0..<8 {
            guard let pivot = (column..<8).max(by: { abs(a[$0][column]) < abs(a[$1][column]) }), abs(a[pivot][column]) > 1e-12 else { return nil }
            a.swapAt(column, pivot)
            for row in 0..<8 where row != column {
                let factor = a[row][column] / a[column][column]
                if factor != 0 { for k in column..<9 { a[row][k] -= factor * a[column][k] } }
            }
        }
        h = (0..<8).map { a[$0][8] / a[$0][$0] } + [1]
    }

    func apply(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
        let w = h[6] * x + h[7] * y + h[8]
        return ((h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w)
    }
}
