import Foundation

/// Pure ambient-light-to-display-brightness response curve.
public enum DMBBrightnessCurve {
    public static let responseShapeRange = -1.0...1.0
    public static let ambientGraphRange = 0.01...30_000.0
    public static let transitionRangeMultiplierRange = 0.5...4.0
    public static let transitionCenterScaleRange = 0.2...2.0

    /// Returns a clamped, normalized position for graph display without altering the sensor value.
    public static func normalizedAmbientGraphPosition(_ ambient: Double) -> Double? {
        guard ambient.isFinite, ambient >= 0 else { return nil }
        let value = min(max(ambient, ambientGraphRange.lowerBound), ambientGraphRange.upperBound)
        return log(value / ambientGraphRange.lowerBound)
            / log(ambientGraphRange.upperBound / ambientGraphRange.lowerBound)
    }

    public static func targetBrightness(
        ambient: Double,
        threshold: Double,
        normal: Double,
        minimum: Double,
        responseShape: Double = 0,
        transitionRange: Double = 1.0,
        transitionCenterScale: Double = 1.0
    ) -> Double {
        let normal = min(max(normal, 0), 1)
        guard ambient >= 0, threshold > 0 else { return normal }
        let minimum = min(max(minimum, 0), normal)
        guard minimum < normal else { return normal }

        let undershoot = normalizedUndershoot(ambient: ambient,
                                              threshold: threshold,
                                              transitionRange: transitionRange,
                                              transitionCenterScale: transitionCenterScale)
        let progressFromMinimum = 1 - undershoot
        let shapedProgress = shapedProgress(progressFromMinimum, shape: responseShape)
        return minimum + (normal - minimum) * shapedProgress
    }

    private static func shapedProgress(_ progress: Double, shape: Double) -> Double {
        let progress = min(max(progress, 0), 1)
        let shape = min(max(shape, responseShapeRange.lowerBound), responseShapeRange.upperBound)
        guard shape != 0 else { return progress }

        if shape < 0 {
            let squared = progress * progress
            let complementSquared = (1 - progress) * (1 - progress)
            let slowerAtEnds = squared / (squared + complementSquared)
            let weight = abs(shape)
            return (1 - weight) * progress + weight * slowerAtEnds
        }

        let root = sqrt(progress)
        let complementRoot = sqrt(1 - progress)
        let fasterAtEnds = root / (root + complementRoot)
        return (1 - shape) * progress + shape * fasterAtEnds
    }

    public static func normalizedUndershoot(
        ambient: Double,
        threshold: Double,
        transitionRange: Double = 1.0,
        transitionCenterScale: Double = 1.0
    ) -> Double {
        guard ambient >= 0, threshold > 0 else { return 0 }

        let endpoints = ambientEndpoints(threshold: threshold,
                                         transitionRange: transitionRange,
                                         transitionCenterScale: transitionCenterScale)
        let darkEndpoint = endpoints.dark
        let brightEndpoint = endpoints.bright
        guard ambient < brightEndpoint else { return 0 }

        let denominator = log(brightEndpoint / darkEndpoint)
        return min(max(log(brightEndpoint / max(ambient, darkEndpoint)) / denominator, 0), 1)
    }

    public static func ambientEndpoints(
        threshold: Double,
        transitionRange: Double = 1.0,
        transitionCenterScale: Double = 1.0
    ) -> (dark: Double, bright: Double) {
        guard threshold > 0 else { return (0, 0) }

        let scale = min(max(transitionCenterScale, transitionCenterScaleRange.lowerBound),
                        transitionCenterScaleRange.upperBound)
        let range = min(max(transitionRange, transitionRangeMultiplierRange.lowerBound),
                        transitionRangeMultiplierRange.upperBound)
        let originalDarkEndpoint = 0.2 * threshold * scale
        let originalBrightEndpoint = 1.6 * threshold * scale
        let logCenter = (log(originalDarkEndpoint) + log(originalBrightEndpoint)) / 2
        let halfLogRange = (log(originalBrightEndpoint) - log(originalDarkEndpoint)) * range / 2

        return (exp(logCenter - halfLogRange), exp(logCenter + halfLogRange))
    }
}
