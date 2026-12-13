import Foundation

/// Pure ambient-light-to-display-brightness response curve.
public enum DMBBrightnessCurve {
    public static let ambientResponseFactorRange = 0.2...2.0

    public static func targetBrightness(
        ambient: Double,
        threshold: Double,
        normal: Double,
        minimum: Double,
        steepness: Double,
        ambientResponseFactor: Double = 1.0
    ) -> Double {
        let normal = min(max(normal, 0), 1)
        guard ambient >= 0, threshold > 0 else { return normal }
        let minimum = min(max(minimum, 0), normal)
        guard minimum < normal else { return normal }

        let factor = min(max(ambientResponseFactor, ambientResponseFactorRange.lowerBound), ambientResponseFactorRange.upperBound)
        let start = 1.6 * threshold * factor
        let full = 0.2 * threshold * factor
        guard ambient < start else { return normal }
        let denominator = log(start / full)
        let undershoot = min(max(log(start / max(ambient, full)) / denominator, 0), 1)
        let safeSteepness = min(max(steepness, 0.5), 2.0)
        return normal - (normal - minimum) * pow(undershoot, 1 / safeSteepness)
    }
}
