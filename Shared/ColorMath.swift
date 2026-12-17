import Foundation
import simd

/// Pure per-pixel color math used to build lookup tables.
enum ColorMath {
    static let luma = SIMD3<Float>(0.2126, 0.7152, 0.0722)

    static func apply(_ input: SIMD3<Float>, film: Film, adjustments a: Adjustments) -> SIMD3<Float> {
        var c = input
        c.x *= 1 + Float(a.wbRed) * 0.018
        c.z *= 1 + Float(a.wbBlue) * 0.018
        c = simd_clamp(c, .zero, .one)
        c = tone(c, a)
        if a.tone != 0 { c = adjustHues(c, skinTone(a.tone)) }
        if film != .original { c = grade(c, film.look, a) }
        c = finish(c, a)
        c = chrome(c, warm: a.colorChrome, blue: a.chromeBlue)
        return simd_clamp(c, .zero, .one)
    }

    /// Brightness first, then highlights and shadows weighted by how bright each pixel is.
    private static func tone(_ input: SIMD3<Float>, _ a: Adjustments) -> SIMD3<Float> {
        guard a.exposure != 0 || a.highlights != 0 || a.shadows != 0 else { return input }
        var c = input * pow(2, Float(a.exposure) * 0.06)
        let y = min(max(simd_dot(c, luma), 0), 1)
        c += SIMD3(repeating: Float(a.shadows) * 0.03 * (1 - y) * (1 - y) + Float(a.highlights) * 0.03 * y * y)
        return simd_clamp(c, .zero, .one)
    }

    /// Contrast, saturation and fade, applied after the film look.
    private static func finish(_ input: SIMD3<Float>, _ a: Adjustments) -> SIMD3<Float> {
        guard a.contrast != 0 || a.saturation != 0 || a.fade != 0 else { return input }
        var c = input
        if a.saturation != 0 {
            let y = simd_dot(c, luma)
            c = simd_clamp(SIMD3(repeating: y) + (c - SIMD3(repeating: y)) * (1 + Float(a.saturation) * 0.06), .zero, .one)
        }
        if a.contrast != 0 {
            for i in 0..<3 {
                let v = c[i], s = v * v * (3 - 2 * v)
                c[i] = v + (s - v) * Float(a.contrast) * 0.08
            }
        }
        if a.fade > 0 {
            let lift = Float(a.fade) * 0.012
            c = SIMD3(repeating: lift) + c * (1 - lift)
        }
        return simd_clamp(c, .zero, .one)
    }

    /// Turns the red-to-yellow range together: negative leans red, positive leans yellow.
    private static func skinTone(_ step: Int) -> [HueBand: HueAdjustment] {
        let degrees = Float(step) * 2.5
        return [.red: .init(hue: degrees), .orange: .init(hue: degrees), .yellow: .init(hue: degrees)]
    }

    /// Channel weights of a colored filter in front of black-and-white film, indexed by Adjustments.monoFilter.
    private static let filterWeights: [SIMD3<Float>] = [[0.45, 0.50, 0.05], [0.60, 0.36, 0.04],
                                                        [0.85, 0.14, 0.01], [0.12, 0.82, 0.06]]
    /// Shadow and highlight tints, indexed by Adjustments.monoToning.
    private static let toning: [(SIMD3<Float>, SIMD3<Float>)] = [
        ([0.07, 0.022, -0.035], [0.11, 0.045, -0.09]), ([-0.04, 0, 0.06], [-0.02, 0.01, 0.07]),
        ([0.03, -0.02, 0.05], [0.06, -0.01, 0.05]), ([-0.02, 0.05, -0.01], [0, 0.06, -0.03])]

    private static func grade(_ input: SIMD3<Float>, _ look: FilmLook, _ a: Adjustments) -> SIMD3<Float> {
        var c = input
        var shadowTint = look.shadowTint, highlightTint = look.highlightTint
        if var weights = look.mono {
            if (1...filterWeights.count).contains(a.monoFilter) { weights = filterWeights[a.monoFilter - 1] }
            if (1...toning.count).contains(a.monoToning) { (shadowTint, highlightTint) = toning[a.monoToning - 1] }
            c = SIMD3(repeating: simd_dot(c, weights))
        } else {
            c = adjustHues(c, look.bands)
            let y = simd_dot(c, luma)
            c = simd_clamp(SIMD3(repeating: y) + (c - SIMD3(repeating: y)) * look.saturation, .zero, .one)
        }
        for i in 0..<3 {
            var v = pow(c[i], look.gamma)
            let s = v * v * (3 - 2 * v)
            v += (s - v) * look.contrast
            c[i] = look.blackLift + min(max(v, 0), 1) * (1 - look.blackLift - look.whiteRoll)
        }
        let y = simd_dot(c, luma)
        let shadow = (1 - y) * (1 - y)
        c += shadowTint * shadow + highlightTint * (y * y)
        return simd_clamp(c, .zero, .one)
    }

    /// Shifts, saturates and brightens each hue range, blending between neighbors so no steps show.
    private static func adjustHues(_ input: SIMD3<Float>, _ bands: [HueBand: HueAdjustment]) -> SIMD3<Float> {
        let high = input.max(), range = high - input.min()
        guard !bands.isEmpty, range > 0 else { return input }
        var hue: Float = if high == input.x { (input.y - input.z) / range }
            else if high == input.y { (input.z - input.x) / range + 2 }
            else { (input.x - input.y) / range + 4 }
        hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)

        let all = HueBand.allCases
        let index = all.lastIndex { hue >= $0.rawValue } ?? all.count - 1
        let next = (index + 1) % all.count
        let end = next == 0 ? 360 : all[next].rawValue
        let t = (hue - all[index].rawValue) / (end - all[index].rawValue)
        let from = bands[all[index]] ?? HueAdjustment(), to = bands[all[next]] ?? HueAdjustment()
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * t }

        let saturation = range / high
        let weight = min(1, saturation * 2.5) // grays stay untouched
        let newHue = (hue + mix(from.hue, to.hue) * weight + 360).truncatingRemainder(dividingBy: 360)
        let newSaturation = min(1, saturation * (1 + (mix(from.saturation, to.saturation) - 1) * weight))
        let value = min(1, high * (1 + (mix(from.luminance, to.luminance) - 1) * weight))
        func channel(_ n: Float) -> Float {
            let k = (n + newHue / 60).truncatingRemainder(dividingBy: 6)
            return value - value * newSaturation * max(0, min(k, 4 - k, 1))
        }
        return SIMD3(channel(5), channel(3), channel(1))
    }

    /// Deepens saturated colors so detail is not lost.
    private static func chrome(_ input: SIMD3<Float>, warm: Int, blue: Int) -> SIMD3<Float> {
        let sat = input.max() - input.min()
        var c = input
        if warm > 0, max(c.x, c.y) >= c.z {
            c *= 1 - sat * sat * 0.018 * Float(warm)
        }
        if blue > 0, input.z > max(input.x, input.y) {
            let k = (input.z - max(input.x, input.y)) * 0.028 * Float(blue)
            c *= SIMD3(1 - k * 1.4, 1 - k, 1 - k * 0.3)
        }
        return c
    }

    static func cube(film: Film, adjustments: Adjustments, size: Int = 32) -> Data {
        let step = 1 / Float(size - 1)
        var values = [Float](repeating: 0, count: size * size * size * 4)
        // One blue layer per core at a time: building the table is the slow part of every film change.
        values.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: size) { b in
                var i = b * size * size * 4
                for g in 0..<size {
                    for r in 0..<size {
                        let c = apply(SIMD3(Float(r), Float(g), Float(b)) * step, film: film, adjustments: adjustments)
                        out[i] = c.x; out[i + 1] = c.y; out[i + 2] = c.z; out[i + 3] = 1
                        i += 4
                    }
                }
            }
        }
        return values.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
