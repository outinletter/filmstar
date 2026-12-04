import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import FilmBoard

struct FilmTests {
    @Test func originalIsUnchanged() {
        let color = SIMD3<Float>(0.2, 0.5, 0.8)
        #expect(ColorMath.apply(color, film: .original, adjustments: Adjustments()) == color)
    }

    @Test func recipesOfMergedFilmsStillOpen() throws {
        let data = Data(#"["realaAce","proNegHi","proNegStd"]"#.utf8)
        #expect(try JSONDecoder().decode([Film].self, from: data) == [.provia, .provia, .astia])
    }

    @Test(arguments: [Film.acros, .monochrome, .hardMono])
    func blackAndWhiteIsGray(film: Film) {
        let out = ColorMath.apply([0.8, 0.3, 0.1], film: film, adjustments: Adjustments())
        #expect(abs(out.x - out.y) < 0.001 && abs(out.y - out.z) < 0.001)
    }

    @Test func velviaIsMoreSaturatedThanEterna() {
        let color = SIMD3<Float>(0.6, 0.4, 0.3)
        let velvia = ColorMath.apply(color, film: .velvia, adjustments: Adjustments())
        let eterna = ColorMath.apply(color, film: .eterna, adjustments: Adjustments())
        #expect(velvia.max() - velvia.min() > eterna.max() - eterna.min())
    }

    @Test func redShiftRaisesRed() {
        var a = Adjustments()
        a.wbRed = 9
        #expect(ColorMath.apply([0.5, 0.5, 0.5], film: .original, adjustments: a).x > 0.5)
    }

    @Test func cubeHasExpectedSize() {
        #expect(ColorMath.cube(film: .provia, adjustments: Adjustments()).count == 32 * 32 * 32 * 4 * 4)
    }

    @Test(arguments: [CGSize(width: 386, height: 700), CGSize(width: 800, height: 340), CGSize(width: 1000, height: 1200)])
    func gridFitsOnOneScreen(size: CGSize) {
        let count = Film.allCases.count
            for aspect: CGFloat in [0.66, 1, 1.45, 2.4] {
            let films = count - 1
            let layout = GridLayout.fit(count: films, in: size, aspect: aspect, spacing: 2)
            let rows = (films + layout.columns - 1) / layout.columns
            #expect(CGFloat(rows) * layout.cell.height + CGFloat(rows - 1) * 2 <= size.height + 0.01)
            #expect(CGFloat(layout.columns) * layout.cell.width + CGFloat(layout.columns - 1) * 2 <= size.width + 0.01)
            #expect(abs(layout.cell.width / layout.cell.height - aspect) < 0.001)
        }
    }

    @Test func comparisonPicksTheLargerArrangement() {
        let phone = CGSize(width: 402, height: 680)
        #expect(GridLayout.stacksVertically(in: phone, aspect: 1.45, spacing: 2))
        #expect(!GridLayout.stacksVertically(in: phone, aspect: 0.45, spacing: 2))
        #expect(!GridLayout.stacksVertically(in: CGSize(width: 800, height: 300), aspect: 1.45, spacing: 2))
    }

    @Test func rendersEveryFilm() async throws {
        let input = try await FilmRenderer.shared.downsample(SamplePhoto.data(), maxPixel: 200)
        var a = Adjustments()
        a.grain = 10
        a.sharpness = -3
        for film in Film.allCases {
            let image = try await FilmRenderer.shared.render(input, film: film, adjustments: a)
            #expect(image.size.width == 200)
        }
    }

    @Test func unreadableDataThrows() async {
        await #expect(throws: PhotoError.self) {
            _ = try await FilmRenderer.shared.downsample(Data([1, 2, 3]), maxPixel: 100)
        }
    }

    @Test func photoInfoReadsPixelSize() {
        let info = PhotoInfo(data: SamplePhoto.data())
        #expect(info.width == 1200 && info.height == 800)
    }

    @Test func exportKeepsCaptureInfoAndCanDropLocation() async throws {
        let source = NSMutableData()
        let sample = CGImageSourceCreateWithData(SamplePhoto.data() as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(sample, 0, nil)!
        let destination = CGImageDestinationCreateWithData(source, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:01:02 03:04:05"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.5, kCGImagePropertyGPSLatitudeRef: "N"],
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        for keepLocation in [true, false] {
            let jpeg = try await FilmRenderer.shared.jpeg(from: source as Data, film: .provia, adjustments: Adjustments(),
                                                          maxPixel: 300, keepLocation: keepLocation)
            let result = CGImageSourceCreateWithData(jpeg as CFData, nil)!
            let properties = CGImageSourceCopyPropertiesAtIndex(result, 0, nil) as! [CFString: Any]
            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
            #expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:01:02 03:04:05")
            #expect((properties[kCGImagePropertyGPSDictionary] != nil) == keepLocation)
        }
    }

    @Test func cropKeepsRatioInsideThePhoto() {
        let square = CropMath.centered(ratio: 1, imageAspect: 1.5)
        #expect(abs(square.width * 1.5 - square.height) < 0.001)
        for corner in CropMath.Corner.allCases {
            let r = CropMath.resized(square, corner: corner, to: CGPoint(x: 2, y: -1), ratio: 1, imageAspect: 1.5)
            #expect(CropMath.full.insetBy(dx: -0.001, dy: -0.001).contains(r))
            #expect(abs(r.width * 1.5 - r.height) < 0.001)
        }
        #expect(CropMath.moved(square, dx: 5, dy: -5).maxX <= 1.001)
    }

    @Test func pinchZoomKeepsShapeAndStaysInside() {
        let start = CropMath.centered(ratio: 1, imageAspect: 1.5)
        for scale: CGFloat in [0.01, 0.5, 1, 2, 100] {
            let r = CropMath.zoomed(start, by: scale)
            #expect(CropMath.full.insetBy(dx: -0.001, dy: -0.001).contains(r))
            #expect(abs(r.width / r.height - start.width / start.height) < 0.001)
            #expect(min(r.width, r.height) >= CropMath.minSide - 0.001)
        }
    }

    @Test func croppedExportHasTheCroppedSize() async throws {
        var a = Adjustments()
        a.crop = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        let input = try await FilmRenderer.shared.downsample(SamplePhoto.data(), maxPixel: 300)
        let image = try await FilmRenderer.shared.render(input, film: .provia, adjustments: a)
        #expect(image.size == CGSize(width: 150, height: 100))
    }

    @Test func recipesSavedBeforeBokehStillDecode() throws {
        let old = #"{"grain":1,"largeGrain":false,"colorChrome":0,"chromeBlue":0,"sharpness":2,"wbRed":0,"wbBlue":0}"#
        let decoded = try JSONDecoder().decode(Adjustments.self, from: Data(old.utf8))
        #expect(decoded.sharpness == 2 && decoded.bokeh == nil)
    }

    @MainActor @Test func oldRecipeStrengthsAreConverted() throws {
        let defaults = UserDefaults(suiteName: "FilmBoardMigrationTests")!
        defaults.removePersistentDomain(forName: "FilmBoardMigrationTests")
        let old: [Recipe?] = [Recipe(film: .velvia, adjustments: Adjustments(grain: 1, colorChrome: 2)), nil, nil]
        defaults.set(try JSONEncoder().encode(old), forKey: "recipes")
        let converted = RecipeStore(defaults: defaults).items[0]?.adjustments
        #expect(converted?.grain == 5 && converted?.colorChrome == 10)
    }

    @MainActor @Test func recipesPersist() {
        let defaults = UserDefaults(suiteName: "FilmBoardTests")!
        defaults.removePersistentDomain(forName: "FilmBoardTests")
        let recipe = Recipe(film: .classicNeg, adjustments: Adjustments(grain: 5))
        RecipeStore(defaults: defaults).save(recipe, in: 1)
        #expect(RecipeStore(defaults: defaults).items == [nil, recipe, nil])
    }
}
