import Foundation
import simd

/// Size math for the resizable Home models. Size factor 1.0 is the load size.
enum SpaceModelSizing {
    static let graceLimits: ClosedRange<Float> = 0.5...4.0
    static let hailMaryLimits: ClosedRange<Float> = 0.5...3.0
    static let blipALimits: ClosedRange<Float> = 0.2...1.0
    /// Gap kept between the viewer's head and a model's near end.
    static let reachHeadClearance: Float = 0.25
    /// Minimum width of the comfortable-reach band.
    static let reachBandWidth: Float = 0.3

    /// Inside the limits: unchanged. Below: lower bound. Above: upper bound.
    static func clampedSizeFactor(_ proposed: Float, limits: ClosedRange<Float>) -> Float {
        if proposed < limits.lowerBound { return limits.lowerBound }
        if proposed > limits.upperBound { return limits.upperBound }
        return proposed
    }

    /// One uniform factor from a gesture scale (mean of the three components),
    /// clamped to the limits. Returns `lastValid` if any component is not
    /// finite or the mean is not greater than zero.
    static func sizeFactor(
        fromScale scale: SIMD3<Float>,
        limits: ClosedRange<Float>,
        lastValid: Float
    ) -> Float {
        guard scale.x.isFinite, scale.y.isFinite, scale.z.isFinite else { return lastValid }
        let mean = (scale.x + scale.y + scale.z) / 3
        guard mean.isFinite, mean > 0 else { return lastValid }
        return clampedSizeFactor(mean, limits: limits)
    }

    static func scaledRadius(_ loadRadius: Float, factor: Float) -> Float {
        loadRadius * factor
    }

    static func scaledProxy(
        center: SIMD3<Float>, radius: Float, factor: Float
    ) -> (center: SIMD3<Float>, radius: Float) {
        (center * factor, radius * factor)
    }

    /// Same hull count and per-hull vertex count; every vertex times `factor`.
    static func scaledHullVertices(
        _ loadVertices: [[SIMD3<Float>]], factor: Float
    ) -> [[SIMD3<Float>]] {
        loadVertices.map { hull in hull.map { $0 * factor } }
    }

    /// loadMass × factor³
    static func scaledMass(_ loadMass: Float, factor: Float) -> Float {
        loadMass * factor * factor * factor
    }

    /// Solid-box inertia; the same formula as OrbitingSpaceModels.boxInertia.
    static func boxInertia(size: SIMD3<Float>, mass: Float) -> SIMD3<Float> {
        let factor = mass / 12.0
        return SIMD3<Float>(
            factor * (size.y * size.y + size.z * size.z),
            factor * (size.x * size.x + size.z * size.z),
            factor * (size.x * size.x + size.y * size.y)
        )
    }

    /// boxInertia(colliderSize × f, mass × f³) × multiplier, i.e. load inertia × f⁵.
    static func scaledLocalInertia(
        loadColliderSize: SIMD3<Float>,
        loadMass: Float,
        factor: Float,
        multiplier: Float = SpaceModelPhysics.rotationalInertiaMultiplier
    ) -> SIMD3<Float> {
        boxInertia(
            size: loadColliderSize * factor,
            mass: scaledMass(loadMass, factor: factor)
        ) * multiplier
    }

    /// lower = max(load.lower, 0.5 × targetSize × f + 0.25)
    /// upper = max(load.upper, lower + 0.3)
    static func scaledComfortableReach(
        load: ClosedRange<Float>, targetSize: Float, factor: Float
    ) -> ClosedRange<Float> {
        let lower = max(load.lowerBound, 0.5 * targetSize * factor + reachHeadClearance)
        let upper = max(load.upperBound, lower + reachBandWidth)
        return lower...upper
    }

    // MARK: Home panel and start button

    /// ContentView.swift `pointsPerMeter`; also the 0.94 × 0.53 m grab zones for
    /// the 1280 × 720-point attachment in ImmersiveView.swift.
    static let panelPointsPerMeter: Float = 1360
    /// Height of the `experience-panel` attachment, ImmersiveView.swift.
    static let panelHeightPoints: Float = 720
    /// `panelRestPosition.y`, ImmersiveView.swift (private there).
    static let panelRestY: Float = -0.07
    /// Scale of the "Movable Screen" entity at load, ImmersiveView.swift.
    static let panelLoadScale: Float = 1.5
    /// Estimate from the ImmersiveView.swift comment "around x=675, y=585".
    static let startButtonCenterYPoints: Float = 585
    /// `ExperienceUIStyle.primaryButtonHeight` (58) × 0.8, TheMomentView.swift.
    static let startButtonHeightPoints: Float = 58 * 0.8
    /// Lower edge of the start button in OrbitingSpaceModels space: -0.34375 m.
    static let startButtonLowerEdge: Float = panelRestY + panelLoadScale
        * (panelHeightPoints / 2 - (startButtonCenterYPoints + startButtonHeightPoints / 2))
        / panelPointsPerMeter
    /// Required gap between the hull top and the button's lower edge.
    static let startButtonClearance: Float = 0.05
    /// Highest allowed hull point: -0.39375 m.
    static let blipAHullTopLine: Float = startButtonLowerEdge - startButtonClearance
    /// Largest tumble angle in today's choreography (tumbleX amplitude).
    static let blipATumbleLimit: Float = 0.22

    /// Hull bounds about the Wrapper origin at size factor 1.0.
    struct HullTopExtents: Equatable {
        /// Highest local y of the hull.
        let maxHeight: Float
        /// sqrt(max|x|² + max|z|²) over the hull's bounding box.
        let horizontalReach: Float
    }

    /// From a bounding box. Returns nil if a value is not finite or the box is empty.
    static func hullTopExtents(
        minimum: SIMD3<Float>, maximum: SIMD3<Float>
    ) -> HullTopExtents? {
        for i in 0..<3 {
            guard minimum[i].isFinite, maximum[i].isFinite, maximum[i] >= minimum[i] else {
                return nil
            }
        }
        let reachX = max(abs(minimum.x), abs(maximum.x))
        let reachZ = max(abs(minimum.z), abs(maximum.z))
        return HullTopExtents(
            maxHeight: maximum.y,
            horizontalReach: (reachX * reachX + reachZ * reachZ).squareRoot()
        )
    }

    /// Bounding box of all hull vertices, then the function above. Nil for no vertices.
    static func hullTopExtents(vertices: [[SIMD3<Float>]]) -> HullTopExtents? {
        var low: SIMD3<Float>?
        var high: SIMD3<Float>?
        for hull in vertices {
            for vertex in hull {
                guard vertex.x.isFinite, vertex.y.isFinite, vertex.z.isFinite else { return nil }
                low = low.map { simd_min($0, vertex) } ?? vertex
                high = high.map { simd_max($0, vertex) } ?? vertex
            }
        }
        guard let low, let high else { return nil }
        return hullTopExtents(minimum: low, maximum: high)
    }

    /// Highest rise of any box point above the center when the body's up axis is
    /// within `tumbleLimit` of world up, at size factor 1.0.
    static func hullTopRise(_ extents: HullTopExtents, tumbleLimit: Float) -> Float {
        let h = max(extents.maxHeight, 0)
        let r = extents.horizontalReach
        if atan2(r, h) >= tumbleLimit {
            return h * cos(tumbleLimit) + r * sin(tumbleLimit)
        }
        return (h * h + r * r).squareRoot()
    }

    /// blipAHullTopLine - sizeFactor × hullTopRise(extents, tumbleLimit).
    static func blipACenterCeiling(
        sizeFactor: Float,
        extents: HullTopExtents,
        tumbleLimit: Float = blipATumbleLimit
    ) -> Float {
        blipAHullTopLine - sizeFactor * hullTopRise(extents, tumbleLimit: tumbleLimit)
    }

    /// Unchanged if target.y <= ceiling. Otherwise y = ceiling and the horizontal
    /// part keeps its direction (fallback (0, -1)) with its length clamped so the
    /// result stays in `reach`.
    static func targetUnderCeiling(
        _ target: SIMD3<Float>,
        ceiling: Float,
        reach: ClosedRange<Float>
    ) -> SIMD3<Float> {
        if target.y <= ceiling { return target }
        let lower = (max(0, reach.lowerBound * reach.lowerBound - ceiling * ceiling)).squareRoot()
        let upper = (max(0, reach.upperBound * reach.upperBound - ceiling * ceiling)).squareRoot()
        var horizontal = SIMD2<Float>(target.x, target.z)
        let length = simd_length(horizontal)
        horizontal = length > 1e-6 ? horizontal / length : SIMD2<Float>(0, -1)
        let clamped = min(max(length, lower), upper)
        horizontal *= clamped
        return SIMD3<Float>(horizontal.x, ceiling, horizontal.y)
    }
}
