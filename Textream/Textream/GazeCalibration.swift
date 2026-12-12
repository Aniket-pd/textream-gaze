import CoreGraphics
import Foundation

nonisolated struct GazeSample: Sendable {
    let pupilOffset: CGPoint
    let yaw: Double
    let pitch: Double

    var features: [Double] { [pupilOffset.x, pupilOffset.y, yaw, pitch] }

    static func median(of samples: [Self]) -> Self {
        let observations = samples.map(\.features)
        let middle = samples.count / 2
        let values = (0..<4).map { feature in
            let sorted = observations.map { $0[feature] }.sorted()
            return (sorted[(samples.count - 1) / 2] + sorted[middle]) / 2
        }
        return Self(pupilOffset: CGPoint(x: values[0], y: values[1]), yaw: values[2], pitch: values[3])
    }
}

struct GazeCalibration {
    // Normalized AppKit coordinates, with the origin at the bottom left.
    static let targets = [
        CGPoint(x: 0.5, y: 0.5),
        CGPoint(x: 0.13, y: 0.82), CGPoint(x: 0.50, y: 0.82), CGPoint(x: 0.87, y: 0.82),
        CGPoint(x: 0.87, y: 0.50), CGPoint(x: 0.87, y: 0.18), CGPoint(x: 0.50, y: 0.18),
        CGPoint(x: 0.13, y: 0.18), CGPoint(x: 0.13, y: 0.50),
    ]
    // Unseen points between calibration targets check how well the fit generalizes.
    static let validationTargets = [CGPoint(x: 0.30, y: 0.66), CGPoint(x: 0.70, y: 0.34)]
    static let allTargets = targets + validationTargets

    private let means: [Double]
    private let scales: [Double]
    private let coefficients: [CGPoint]

    init?(samples: [GazeSample], targets: [CGPoint] = GazeCalibration.targets) {
        guard samples.count == targets.count, targets.count >= Self.targets.count else { return nil }
        let rows = samples.map(\.features)
        let count = Double(rows.count)
        // Limit amplification of tiny landmark fluctuations when the viewer
        // holds their head still or one feature varies little during calibration.
        let minimumScales = [0.012, 0.012, 0.045, 0.045]
        let means = minimumScales.indices.map { column in
            rows.reduce(0) { $0 + $1[column] } / count
        }
        let scales = minimumScales.indices.map { column in
            let variance = rows.reduce(0) { sum, row in
                let deviation = row[column] - means[column]
                return sum + deviation * deviation
            } / count
            return max(minimumScales[column], variance.squareRoot())
        }
        let normalized = rows.map { Self.normalize($0, means: means, scales: scales) }
        let columns = normalized[0].indices
        // Solve ridge regression for screen x and y together. The first
        // coefficient is the intercept and is left unpenalized.
        var system = Array(repeating: Array(repeating: 0.0, count: columns.count + 2), count: columns.count)
        for (row, target) in zip(normalized, targets) {
            for i in columns {
                for j in columns {
                    system[i][j] += row[i] * row[j]
                }
                system[i][columns.count] += row[i] * target.x
                system[i][columns.count + 1] += row[i] * target.y
            }
        }
        for i in columns.dropFirst() {
            system[i][i] += 0.45
        }
        guard let coefficients = Self.solve(system) else { return nil }
        self.means = means
        self.scales = scales
        self.coefficients = coefficients

        let errors = zip(samples, targets).map { sample, target in
            let point = estimate(sample)
            return CGPoint(x: point.x - target.x, y: point.y - target.y)
        }
        let errorX = (errors.reduce(0) { $0 + $1.x * $1.x } / count).squareRoot()
        let errorY = (errors.reduce(0) { $0 + $1.y * $1.y } / count).squareRoot()
        guard errorX < 0.16, errorY < 0.16 else { return nil }
    }

    func estimate(_ sample: GazeSample) -> CGPoint {
        zip(Self.normalize(sample.features, means: means, scales: scales), coefficients).reduce(.zero) { point, pair in
            CGPoint(x: point.x + pair.0 * pair.1.x, y: point.y + pair.0 * pair.1.y)
        }
    }

    private static func normalize(_ row: [Double], means: [Double], scales: [Double]) -> [Double] {
        [1] + row.indices.map { (row[$0] - means[$0]) / scales[$0] }
    }

    private static func solve(_ system: [[Double]]) -> [CGPoint]? {
        var matrix = system
        let count = matrix.count
        for column in 0..<count {
            let pivot = (column..<count).max { abs(matrix[$0][column]) < abs(matrix[$1][column]) } ?? column
            guard abs(matrix[pivot][column]) > 1e-9 else { return nil }
            matrix.swapAt(column, pivot)
            let divisor = matrix[column][column]
            for index in column..<(count + 2) {
                matrix[column][index] /= divisor
            }
            for row in 0..<count where row != column {
                let factor = matrix[row][column]
                for index in column..<(count + 2) {
                    matrix[row][index] -= factor * matrix[column][index]
                }
            }
        }
        return matrix.map { CGPoint(x: $0[count], y: $0[count + 1]) }
    }
}

struct GazeFixation {
    enum Location {
        case reading, nearby, distant
    }

    private struct Candidate {
        let anchor: CGPoint
        let since: TimeInterval
        var average: CGPoint
        var count = 1
        var isDistant: Bool
    }

    private var candidate: Candidate?
    private var lastFrame: TimeInterval?
    private var mayMoveAt: TimeInterval = -.infinity

    mutating func update(_ estimate: CGPoint?, at time: TimeInterval, location: Location) -> CGPoint? {
        guard let estimate, estimate.x.isFinite, estimate.y.isFinite,
              location != .reading, time >= mayMoveAt else {
            candidate = nil
            return nil
        }
        if let lastFrame, time - lastFrame > 0.3 {
            candidate = nil
        }
        lastFrame = time
        let point = CGPoint(x: min(max(estimate.x, 0), 1), y: min(max(estimate.y, 0), 1))
        guard var candidate, hypot(candidate.anchor.x - point.x, candidate.anchor.y - point.y) < 0.08 else {
            candidate = Candidate(anchor: point, since: time, average: point, isDistant: location == .distant)
            return nil
        }
        candidate.count += 1
        let count = Double(candidate.count)
        candidate.average.x += (point.x - candidate.average.x) / count
        candidate.average.y += (point.y - candidate.average.y) / count
        candidate.isDistant = candidate.isDistant && location == .distant
        let dwell: TimeInterval = candidate.isDistant ? 0.24 : 0.45
        guard candidate.count >= 3, time - candidate.since >= dwell else {
            self.candidate = candidate
            return nil
        }
        self.candidate = nil
        return candidate.average
    }

    mutating func didMove(at time: TimeInterval) {
        // Give the reader time to find the text after the window moves.
        mayMoveAt = time + 0.28
    }
}

enum GazeOverlayPlacement {
    static func screenPoint(for target: CGPoint, in visibleFrame: CGRect) -> CGPoint {
        CGPoint(x: visibleFrame.minX + min(max(target.x, 0), 1) * visibleFrame.width,
                y: visibleFrame.minY + min(max(target.y, 0), 1) * visibleFrame.height)
    }

    static func readingArea(around frame: CGRect, in visibleFrame: CGRect, calibrationError: CGSize) -> CGRect {
        // Cover the space between the fixation and the overlay as well as
        // estimation error when looking at words along the panel's edges.
        let horizontalMargin = min(160, max(72, visibleFrame.width * (0.04 + 0.5 * calibrationError.width)))
        let verticalMargin = min(120, max(72, visibleFrame.height * (0.055 + 0.5 * calibrationError.height)))
        return frame.insetBy(dx: -horizontalMargin, dy: -verticalMargin)
    }

    static func frame(near target: CGPoint, size: CGSize, in visibleFrame: CGRect) -> CGRect {
        let point = screenPoint(for: target, in: visibleFrame)
        let margin: CGFloat = 12
        let gap: CGFloat = 20
        let bounds = visibleFrame.insetBy(dx: margin, dy: margin)
        let size = CGSize(width: min(size.width, bounds.width), height: min(size.height, bounds.height))
        let below = point.y - gap - size.height
        let preferredY = below >= bounds.minY ? below : point.y + gap
        return CGRect(
            x: min(max(point.x - size.width / 2, bounds.minX), bounds.maxX - size.width),
            y: min(max(preferredY, bounds.minY), bounds.maxY - size.height),
            width: size.width,
            height: size.height
        )
    }
}
