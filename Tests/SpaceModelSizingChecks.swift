// Run from the repository root:
// swiftc 'Space Dots/SpaceModelPhysics.swift' 'Space Dots/SpaceModelSizing.swift' Tests/SpaceModelSizingChecks.swift -o /tmp/space-model-sizing-checks && /tmp/space-model-sizing-checks
import Foundation
import simd

@main
struct SpaceModelSizingChecks {
    typealias S = SpaceModelSizing

    static let allLimits: [ClosedRange<Float>] = [S.graceLimits, S.hailMaryLimits, S.blipALimits]
    // Grace, Hail Mary, Blip-A.
    static let targetSizes: [Float] = [0.0816, 0.2646, 1.50]
    static let masses: [Float] = [2.4, 5.2, 6.0]
    static let loadReaches: [ClosedRange<Float>] = [0.42...0.78, 0.42...0.78, 1.0...1.4]
    static let hoverHalfExtents: [Float] = [1.10, 1.10, 1.8]

    static func near(_ a: Float, _ b: Float, relative: Float = 1e-4, line: UInt = #line) {
        let scale = max(abs(a), abs(b), 1e-9)
        precondition(abs(a - b) <= relative * scale, "Expected \(b), got \(a) (line \(line))")
    }

    static func near(_ a: SIMD3<Float>, _ b: SIMD3<Float>, relative: Float = 1e-4, line: UInt = #line) {
        near(a.x, b.x, relative: relative, line: line)
        near(a.y, b.y, relative: relative, line: line)
        near(a.z, b.z, relative: relative, line: line)
    }

    static func main() {
        checkClamp()
        checkInvalidScales()
        checkDirection()
        checkGeometry()
        checkMass()
        checkInertia()
        checkReach()
        checkHoverFit()
        checkButtonCeiling()
        print("PASS: SpaceModelSizing checks")
    }

    static func checkClamp() {
        for limits in allLimits {
            let lo = limits.lowerBound, hi = limits.upperBound
            let mid = (lo + hi) / 2
            precondition(S.clampedSizeFactor(lo, limits: limits) == lo)
            precondition(S.clampedSizeFactor(hi, limits: limits) == hi)
            precondition(S.clampedSizeFactor(mid, limits: limits) == mid)
            precondition(S.clampedSizeFactor(lo - 0.1, limits: limits) == lo)
            precondition(S.clampedSizeFactor(hi + 1, limits: limits) == hi)
            precondition(S.clampedSizeFactor(0, limits: limits) == lo)
        }
    }

    static func checkInvalidScales() {
        let limits = S.graceLimits
        let last: Float = 1.7
        let bad: [SIMD3<Float>] = [
            [.nan, 1, 1], [1, .nan, 1], [1, 1, .nan],
            [.infinity, 1, 1], [1, -.infinity, 1],
            [0, 0, 0], [-1, -1, -1], [-2, 1, 0.5],
        ]
        for scale in bad {
            precondition(S.sizeFactor(fromScale: scale, limits: limits, lastValid: last) == last,
                "Invalid scale \(scale) should return lastValid")
        }
        near(S.sizeFactor(fromScale: [1.2, 1.5, 1.8], limits: limits, lastValid: last), 1.5)
        // Above and below limits clamp.
        precondition(S.sizeFactor(fromScale: [9, 9, 9], limits: limits, lastValid: 1) == limits.upperBound)
        precondition(S.sizeFactor(fromScale: [0.01, 0.01, 0.01], limits: limits, lastValid: 1) == limits.lowerBound)
    }

    static func checkDirection() {
        for limits in allLimits {
            var previous: Float = -.infinity
            var previousScale: Float = 0
            for step in 1...80 {
                let scale = Float(step) * 0.05
                let f = S.sizeFactor(fromScale: SIMD3(repeating: scale), limits: limits, lastValid: 1)
                precondition(f >= previous, "Factor must not decrease")
                if scale > limits.lowerBound && scale < limits.upperBound
                    && previousScale > limits.lowerBound {
                    precondition(f > previous, "Factor must strictly increase inside the limits")
                }
                previous = f
                previousScale = scale
            }
        }
    }

    static func checkGeometry() {
        let hullA: [SIMD3<Float>] = [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]]
        let hullB: [SIMD3<Float>] = [[-1, -1, -1], [1, -1, -1], [1, 1, -1], [-1, 1, 1], [0.5, 0.2, 0.3], [0, 0, 2]]
        let hulls = [hullA, hullB]
        let center = SIMD3<Float>(0.1, -0.2, 0.3)
        for f: Float in [0.2, 1.0, 4.0] {
            near(S.scaledRadius(0.37, factor: f), 0.37 * f)
            let proxy = S.scaledProxy(center: center, radius: 0.37, factor: f)
            near(proxy.center, center * f)
            near(proxy.radius, 0.37 * f)
            let scaled = S.scaledHullVertices(hulls, factor: f)
            precondition(scaled.count == hulls.count)
            for (i, hull) in hulls.enumerated() {
                precondition(scaled[i].count == hull.count)
                for (j, vertex) in hull.enumerated() { near(scaled[i][j], vertex * f) }
            }
        }
        precondition(S.scaledHullVertices([], factor: 2).isEmpty)
    }

    static func checkMass() {
        for m in masses {
            near(S.scaledMass(m, factor: 1), m)
            for f: Float in [0.2, 0.5, 3.0, 4.0] { near(S.scaledMass(m, factor: f), m * f * f * f) }
        }
        near(S.scaledMass(5.2, factor: 3), 140.4)
    }

    static func checkInertia() {
        let sizes: [SIMD3<Float>] = [[0.08, 0.06, 0.05], [0.26, 0.2, 0.15], [1.5, 0.4, 1.2]]
        for (size, mass) in zip(sizes, masses) {
            let base = S.boxInertia(size: size, mass: mass)
            let atOne = S.scaledLocalInertia(loadColliderSize: size, loadMass: mass, factor: 1)
            near(atOne, base * 1.35)
            for f: Float in [0.2, 0.5, 3.0, 4.0] {
                let scaled = S.scaledLocalInertia(loadColliderSize: size, loadMass: mass, factor: f)
                near(scaled, atOne * pow(f, 5), relative: 1e-4)
            }
        }
        // Known value: 1x1x1 box of mass 12 has inertia 2 on each axis.
        near(S.boxInertia(size: [1, 1, 1], mass: 12), SIMD3(repeating: 2))
    }

    static func checkReach() {
        let blip = loadReaches[2], blipTarget = targetSizes[2]
        for f: Float in [0.2, 0.5, 0.8, 1.0] {
            let r = S.scaledComfortableReach(load: blip, targetSize: blipTarget, factor: f)
            precondition(r.lowerBound == 1.0 && r.upperBound == 1.4,
                "Blip-A reach at \(f) was \(r)")
        }
        let hm = S.scaledComfortableReach(load: loadReaches[1], targetSize: targetSizes[1], factor: 3.0)
        near(hm.lowerBound, 0.647, relative: 1e-3)
        near(hm.upperBound, 0.947, relative: 1e-3)

        for i in 0..<3 {
            for f: Float in [0.2, 0.5, 1.0, 2.0, 3.0, 4.0] {
                let r = S.scaledComfortableReach(load: loadReaches[i], targetSize: targetSizes[i], factor: f)
                precondition(r.upperBound >= r.lowerBound + 0.3 - 1e-6)
                precondition(r.lowerBound >= loadReaches[i].lowerBound)
            }
        }
    }

    static func checkHoverFit() {
        for i in 0..<3 {
            let halfSize = max(targetSizes[i] * 1.05, 0.025) / 2 * allLimits[i].upperBound
            precondition(halfSize < hoverHalfExtents[i],
                "Model \(i) at its upper limit does not fit the hover box")
        }
    }

    static func checkButtonCeiling() {
        let minimum = SIMD3<Float>(-0.66219, -0.11213, -0.25075)
        let maximum = SIMD3<Float>(0.83781, 0.10746, 0.25085)
        let extents = S.hullTopExtents(minimum: minimum, maximum: maximum)!

        // Property 1: button edge constants.
        precondition(abs(S.startButtonLowerEdge - -0.34375) < 1e-5)
        precondition(abs(S.blipAHullTopLine - -0.39375) < 1e-5)

        // Property 2: ceiling values and direction.
        precondition(abs(S.blipACenterCeiling(sizeFactor: 0.2, extents: extents) - -0.4529) < 1e-3)
        precondition(abs(S.blipACenterCeiling(sizeFactor: 0.5, extents: extents) - -0.5416) < 1e-3)
        precondition(abs(S.blipACenterCeiling(sizeFactor: 1.0, extents: extents) - -0.6895) < 1e-3)
        let rise = S.hullTopRise(extents, tumbleLimit: S.blipATumbleLimit)
        var previous: Float = -.infinity
        for step in stride(from: 100, through: 20, by: -1) {
            let f = Float(step) / 100
            let c = S.blipACenterCeiling(sizeFactor: f, extents: extents)
            precondition(abs(c - (S.blipAHullTopLine - f * rise)) < 1e-6)
            precondition(c >= previous - 1e-7, "Ceiling must not drop as the factor drops")
            precondition(c > -1.0)
            previous = c
        }

        // Property 3: hull top at the ceiling.
        for f: Float in [0.2, 0.5, 1.0] {
            let ceiling = S.blipACenterCeiling(sizeFactor: f, extents: extents)
            var corners: [SIMD3<Float>] = []
            for x in [minimum.x, maximum.x] {
                for y in [minimum.y, maximum.y] {
                    for z in [minimum.z, maximum.z] { corners.append(SIMD3(x, y, z) * f) }
                }
            }
            for direction in 0..<24 {
                let azimuth = Float(direction) / 24 * 2 * .pi
                let axis = SIMD3<Float>(cos(azimuth), 0, sin(azimuth))
                for tilt: Float in [0, 0.11, 0.22] {
                    let swing = simd_quatf(angle: tilt, axis: axis)
                    for heading in 0..<12 {
                        let twist = simd_quatf(angle: Float(heading) / 12 * 2 * .pi, axis: [0, 1, 0])
                        let q = swing * twist
                        for corner in corners {
                            let top = ceiling + q.act(corner).y
                            precondition(top <= S.blipAHullTopLine + 1e-5,
                                "Hull top \(top) over the line at factor \(f)")
                        }
                    }
                }
            }
        }

        // Property 4: targets under the ceiling stay in reach.
        for ceiling: Float in [-0.45, -0.56, -0.71] {
            for length in stride(from: Float(1.0), through: 1.4, by: 0.05) {
                for step in 0..<72 {
                    let azimuth = Float(step) / 72 * 2 * .pi
                    for elevation in stride(from: Float(-0.9), through: 0.9, by: 0.1) {
                        let ring = cos(elevation)
                        let target = SIMD3<Float>(
                            ring * cos(azimuth), sin(elevation), ring * sin(azimuth)) * length
                        let result = S.targetUnderCeiling(target, ceiling: ceiling, reach: 1.0...1.4)
                        precondition(result.y <= ceiling + 1e-6)
                        let resultLength = simd_length(result)
                        precondition(resultLength >= 1.0 - 1e-4 && resultLength <= 1.4 + 1e-4,
                            "Length \(resultLength) outside reach")
                        if target.y <= ceiling { precondition(result == target) }
                    }
                }
            }
        }

        // The sqrt branch: a tall, narrow box.
        let tall = S.HullTopExtents(maxHeight: 1.0, horizontalReach: 0.1)
        near(S.hullTopRise(tall, tumbleLimit: 0.22), (1.0 + 0.01).squareRoot())

        // Invalid input.
        precondition(S.hullTopExtents(vertices: []) == nil)
        precondition(S.hullTopExtents(vertices: [[]]) == nil)
        precondition(S.hullTopExtents(minimum: [.nan, 0, 0], maximum: [1, 1, 1]) == nil)
        precondition(S.hullTopExtents(minimum: [0, 0, 0], maximum: [1, .infinity, 1]) == nil)
        precondition(S.hullTopExtents(minimum: [0, 0, 0], maximum: [1, -1, 1]) == nil)
        // A NaN or infinite vertex must not be dropped by simd_min/simd_max.
        precondition(S.hullTopExtents(vertices: [[[0, 0, 0], [.nan, 1, 1]], [[1, 1, 1]]]) == nil)
        precondition(S.hullTopExtents(vertices: [[[1, 1, 1]], [[0, .infinity, 0]]]) == nil)
        let fromVertices = S.hullTopExtents(vertices: [[minimum, [0, 0, 0]], [maximum]])
        precondition(fromVertices == extents)
    }
}
