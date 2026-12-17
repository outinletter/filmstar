import Foundation

/// Hue ranges a look can treat separately, with their center angle in degrees.
enum HueBand: Float, CaseIterable, Sendable {
    case red = 0, orange = 30, yellow = 60, green = 120, cyan = 180, blue = 230, magenta = 310
}

struct HueAdjustment: Sendable, Equatable {
    /// Hue rotation in degrees.
    var hue: Float = 0
    var saturation: Float = 1
    var luminance: Float = 1
}

/// Color recipe of one film look. These are hand-tuned approximations, not official LUTs.
struct FilmLook: Sendable, Equatable {
    var contrast: Float = 0
    var saturation: Float = 1
    var blackLift: Float = 0
    var whiteRoll: Float = 0
    var gamma: Float = 1
    var shadowTint: SIMD3<Float> = .zero
    var highlightTint: SIMD3<Float> = .zero
    var bands: [HueBand: HueAdjustment] = [:]
    /// Channel weights for black-and-white conversion; nil keeps color.
    var mono: SIMD3<Float>? = nil
    /// Grain that belongs to the film itself, as soft-light noise strength.
    var grain: Float = 0
    /// Sharpening that belongs to the film itself, on the same scale as one step of Sharpness x 5 (0...1).
    var sharpen: Float = 0
    /// Size of the detail that is sharpened, -5 (finest) ... 5 (coarsest).
    var fineness = 0
    /// How strong an edge must be before it is sharpened, 0 ... 10; 0 sharpens even low-contrast areas.
    var threshold = 0
}

/// Display names are our own, not camera makers' trademarks. Raw values are internal and stay stable for saved recipes.
enum Film: String, CaseIterable, Identifiable, Codable, Sendable {
    // The order is the grid order: base looks, vivid and soft, muted and warm, faded, then black and white.
    case original, provia, neutral, detail, velvia, astia
    case classicChrome, classicNeg, nostalgicNeg, golden, eterna, fadedPrint, bleachBypass
    case monochrome, acros, hardMono, sepia

    var id: String { rawValue }

    /// Recipes saved with a film that has since been merged open with the film that replaced it.
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        let merged: [String: Film] = ["realaAce": .provia, "proNegHi": .provia, "proNegStd": .astia]
        guard let film = Film(rawValue: raw) ?? merged[raw] else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown film \(raw)")
        }
        self = film
    }

    var name: String {
        switch self {
        case .original: String(localized: "Original")
        case .provia: "Standard"
        case .velvia: "Vivid"
        case .astia: "Soft"
        case .classicChrome: "Documentary"
        case .classicNeg: "Retro Negative"
        case .nostalgicNeg: "Warm Album"
        case .golden: "Golden Negative"
        case .eterna: "Cinema"
        case .fadedPrint: "Faded Print"
        case .bleachBypass: "Bleach Bypass"
        case .acros: "Fine Mono"
        case .monochrome: "Mono"
        case .hardMono: "Hard Mono"
        case .sepia: "Sepia"
        case .detail: "Detail"
        case .neutral: "Neutral"
        }
    }

    var summary: String {
        switch self {
        case .original: String(localized: "Your photo without any effect.")
        case .provia: String(localized: "Neutral, standard color for any subject.")
        case .velvia: String(localized: "Vivid color and strong contrast for landscapes.")
        case .astia: String(localized: "Bright, gentle tones for portraits.")
        case .classicChrome: String(localized: "Muted color and firm shadows, documentary style.")
        case .classicNeg: String(localized: "High contrast, restrained color and deep shadows.")
        case .nostalgicNeg: String(localized: "Warm highlights like an old photo album.")
        case .golden: String(localized: "Sunny yellow warmth with light, open tones.")
        case .eterna: String(localized: "Low saturation, soft cinematic tones.")
        case .fadedPrint: String(localized: "Lifted blacks and pale color like an aged print.")
        case .bleachBypass: String(localized: "Very low saturation with high contrast.")
        case .acros: String(localized: "Fine black and white with rich shadow detail.")
        case .monochrome: String(localized: "Standard black and white.")
        case .hardMono: String(localized: "Punchy black and white with heavy grain.")
        case .sepia: String(localized: "Warm brown monochrome.")
        case .detail: String(localized: "Calm contrast with fine sharpening that keeps small details, for landscapes.")
        case .neutral: String(localized: "Flat, low-contrast color that leaves room for your own edits.")
        }
    }

    var look: FilmLook {
        switch self {
        case .original:
            FilmLook()
        case .provia:
            FilmLook(contrast: 0.18, saturation: 1.03, gamma: 0.98)
        case .velvia:
            FilmLook(contrast: 0.42, saturation: 1.45, gamma: 1.06, shadowTint: [0, -0.012, 0.02],
                     bands: [.red: .init(saturation: 1.12, luminance: 0.94),
                             .green: .init(hue: 8, saturation: 1.25, luminance: 0.9),
                             .blue: .init(hue: 6, saturation: 1.2, luminance: 0.82)])
        case .astia:
            FilmLook(contrast: -0.12, saturation: 0.9, blackLift: 0.05, gamma: 0.89,
                     highlightTint: [0.016, 0.003, 0.001],
                     bands: [.red: .init(saturation: 0.85, luminance: 1.06),
                             .orange: .init(saturation: 0.9, luminance: 1.1),
                             .green: .init(saturation: 0.85, luminance: 1.06),
                             .blue: .init(hue: -8, saturation: 0.95, luminance: 1.06)])
        case .classicChrome:
            FilmLook(contrast: 0.3, saturation: 0.66, whiteRoll: 0.03, shadowTint: [-0.02, 0.008, 0.015],
                     highlightTint: [0.025, 0.01, -0.03],
                     bands: [.red: .init(hue: 10, saturation: 0.85, luminance: 0.92),
                             .yellow: .init(hue: -12, saturation: 0.85),
                             .green: .init(hue: -22, saturation: 0.6, luminance: 0.88),
                             .blue: .init(hue: -24, saturation: 0.75, luminance: 0.85)])
        case .classicNeg:
            FilmLook(contrast: 0.45, saturation: 0.82, blackLift: 0.02, shadowTint: [-0.05, 0.032, 0.03],
                     highlightTint: [0.055, -0.012, -0.03],
                     bands: [.red: .init(hue: -6, saturation: 1.1, luminance: 0.9),
                             .yellow: .init(hue: -16, saturation: 0.8),
                             .green: .init(hue: 36, saturation: 0.55, luminance: 0.82),
                             .blue: .init(hue: -30, saturation: 0.7)])
        case .nostalgicNeg:
            FilmLook(contrast: 0.02, saturation: 1.06, blackLift: 0.04, whiteRoll: 0.03, gamma: 0.92,
                     shadowTint: [0.035, 0, -0.03], highlightTint: [0.1, 0.045, -0.08],
                     bands: [.yellow: .init(hue: -10, saturation: 1.12),
                             .green: .init(hue: -24, saturation: 0.75),
                             .blue: .init(hue: -18, saturation: 0.65)])
        case .golden:
            FilmLook(contrast: 0.06, saturation: 1.04, blackLift: 0.035, gamma: 0.88,
                     shadowTint: [0.01, 0.012, -0.018], highlightTint: [0.085, 0.05, -0.075],
                     bands: [.orange: .init(hue: 4, saturation: 1.1, luminance: 1.08),
                             .yellow: .init(hue: -12, saturation: 1.25, luminance: 1.08),
                             .green: .init(hue: -26, saturation: 0.8, luminance: 1.05),
                             .blue: .init(hue: -16, saturation: 0.75)])
        case .eterna:
            FilmLook(contrast: -0.3, saturation: 0.6, blackLift: 0.09, whiteRoll: 0.07,
                     shadowTint: [-0.03, 0.012, 0.024], highlightTint: [0.012, 0.006, -0.012],
                     bands: [.orange: .init(saturation: 1.15), .green: .init(hue: 14, saturation: 0.75)])
        case .fadedPrint:
            FilmLook(contrast: -0.14, saturation: 0.68, blackLift: 0.15, whiteRoll: 0.07, gamma: 0.94,
                     shadowTint: [-0.01, 0.018, 0.03], highlightTint: [0.05, 0.018, -0.03],
                     bands: [.red: .init(hue: -8, saturation: 0.9), .blue: .init(hue: -20, saturation: 0.7)])
        case .bleachBypass:
            FilmLook(contrast: 0.7, saturation: 0.3, gamma: 1.08, shadowTint: [-0.012, 0, 0.014],
                     highlightTint: [0.012, 0.012, 0])
        case .acros:
            FilmLook(contrast: 0.36, gamma: 1.06, mono: [0.44, 0.48, 0.08], grain: 0.12)
        case .monochrome:
            FilmLook(contrast: -0.04, blackLift: 0.04, gamma: 0.94, mono: [0.2126, 0.7152, 0.0722])
        case .hardMono:
            FilmLook(contrast: 0.85, gamma: 1.12, mono: [0.55, 0.40, 0.05], grain: 0.42)
        case .sepia:
            FilmLook(contrast: 0.08, blackLift: 0.045, whiteRoll: 0.03, shadowTint: [0.07, 0.022, -0.035],
                     highlightTint: [0.11, 0.045, -0.09], mono: [0.2126, 0.7152, 0.0722])
        case .detail:
            FilmLook(contrast: -0.1, saturation: 0.96, blackLift: 0.015, sharpen: 0.6, fineness: -4, threshold: 0)
        case .neutral:
            FilmLook(contrast: -0.2, saturation: 0.82, blackLift: 0.03)
        }
    }
}

/// Camera-style adjustments applied on top of a film look.
struct Adjustments: Codable, Equatable, Sendable {
    /// Highest step of grain and deep color; 0 is off.
    static let maxStrength = 10

    var grain = 0           // 0...10
    var largeGrain = false
    var colorChrome = 0     // 0...10
    var chromeBlue = 0      // 0...10
    var sharpness = 0      // -5...5
    var wbRed = 0          // -9...9
    var wbBlue = 0         // -9...9
    /// Part of the photo to keep, in unit coordinates from the top-left; nil keeps all of it.
    var crop: CGRect?
    /// Background blur 1...10; nil is off. Optional so recipes saved earlier still decode.
    var bokeh: Int?
    /// A point on the subject to keep sharp, in unit coordinates of the uncropped photo; nil keeps all.
    var focus: CGPoint?
    // Everyday photo-editor controls. Each is a step count; 0 is off.
    var exposure = 0        // -10...10, brightness
    var contrast = 0        // -10...10
    var highlights = 0      // -10...10, negative recovers bright areas
    var shadows = 0         // -10...10, positive opens dark areas
    var saturation = 0      // -10...10
    var fade = 0            // 0...10, lifts the blacks
    var vignette = 0        // 0...10, darkens the corners
    var sharpFineness = 0   // -5...5, size of the detail that is sharpened (negative is finer)
    var sharpThreshold = 0  // 0...10, higher sharpens only strong edges
    var tone = 0            // -4...4, negative pushes skin toward red, positive toward yellow
    var monoFilter = 0      // 0...4: film's own, yellow, orange, red, green; black-and-white films only
    var monoToning = 0      // 0...4: film's own, sepia, blue, purple, green; black-and-white films only

    /// What people most often apply to a photo: a touch of brightness, contrast, color and sharpness,
    /// tamed highlights, opened shadows and a light vignette. Shown on every film in the overview.
    static let popular = Adjustments(sharpness: 2, exposure: 1, contrast: 2, highlights: -3, shadows: 3,
                                     saturation: 1, vignette: 2)

    /// The same framing without any look, for showing the original.
    var framingOnly: Adjustments { Adjustments(crop: crop) }
}

struct Recipe: Codable, Equatable, Sendable {
    var film: Film
    var adjustments: Adjustments
}

extension Adjustments {
    /// Recipes saved by earlier versions lack the newer keys, so every key is optional.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grain = try c.decodeIfPresent(Int.self, forKey: .grain) ?? 0
        largeGrain = try c.decodeIfPresent(Bool.self, forKey: .largeGrain) ?? false
        colorChrome = try c.decodeIfPresent(Int.self, forKey: .colorChrome) ?? 0
        chromeBlue = try c.decodeIfPresent(Int.self, forKey: .chromeBlue) ?? 0
        sharpness = try c.decodeIfPresent(Int.self, forKey: .sharpness) ?? 0
        wbRed = try c.decodeIfPresent(Int.self, forKey: .wbRed) ?? 0
        wbBlue = try c.decodeIfPresent(Int.self, forKey: .wbBlue) ?? 0
        crop = try c.decodeIfPresent(CGRect.self, forKey: .crop)
        bokeh = try c.decodeIfPresent(Int.self, forKey: .bokeh)
        focus = try c.decodeIfPresent(CGPoint.self, forKey: .focus)
        exposure = try c.decodeIfPresent(Int.self, forKey: .exposure) ?? 0
        contrast = try c.decodeIfPresent(Int.self, forKey: .contrast) ?? 0
        highlights = try c.decodeIfPresent(Int.self, forKey: .highlights) ?? 0
        shadows = try c.decodeIfPresent(Int.self, forKey: .shadows) ?? 0
        saturation = try c.decodeIfPresent(Int.self, forKey: .saturation) ?? 0
        fade = try c.decodeIfPresent(Int.self, forKey: .fade) ?? 0
        vignette = try c.decodeIfPresent(Int.self, forKey: .vignette) ?? 0
        sharpFineness = try c.decodeIfPresent(Int.self, forKey: .sharpFineness) ?? 0
        sharpThreshold = try c.decodeIfPresent(Int.self, forKey: .sharpThreshold) ?? 0
        tone = try c.decodeIfPresent(Int.self, forKey: .tone) ?? 0
        monoFilter = try c.decodeIfPresent(Int.self, forKey: .monoFilter) ?? 0
        monoToning = try c.decodeIfPresent(Int.self, forKey: .monoToning) ?? 0
    }
}
