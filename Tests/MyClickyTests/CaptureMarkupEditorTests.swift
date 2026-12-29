import AppKit
import XCTest
@testable import MyClicky

@MainActor
final class CaptureMarkupEditorTests: XCTestCase {
    func testAspectFitCentersImageWithoutChangingItsRatio() {
        let rect = CaptureMarkupEditor.aspectFit(
            imageSize: CGSize(width: 200, height: 100),
            in: CGSize(width: 300, height: 300)
        )

        XCTAssertEqual(rect, CGRect(x: 0, y: 75, width: 300, height: 150))
    }

    func testWidthFitUsesAllHorizontalSpaceAndPreservesRatio() {
        let size = CaptureMarkupEditor.widthFit(
            imageSize: CGSize(width: 200, height: 100),
            width: 600
        )

        XCTAssertEqual(size, CGSize(width: 600, height: 300))
    }

    func testRendererPreservesResolutionAndDrawsMarkup() throws {
        let image = NSImage(size: NSSize(width: 200, height: 100))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 200, height: 100).fill()
        image.unlockFocus()

        let annotation = CaptureMarkupAnnotation(
            kind: .rectangle(CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.9, y: 0.9)),
            color: .red
        )
        var sourceRect = CGRect(origin: .zero, size: image.size)
        let source = try XCTUnwrap(image.cgImage(forProposedRect: &sourceRect, context: nil, hints: nil))
        let rendered = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation]))
        var rect = CGRect(origin: .zero, size: rendered.size)
        let cgImage = try XCTUnwrap(rendered.cgImage(forProposedRect: &rect, context: nil, hints: nil))

        XCTAssertEqual(cgImage.width, source.width)
        XCTAssertEqual(cgImage.height, source.height)

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        let edge = try XCTUnwrap(bitmap.colorAt(x: cgImage.width / 10, y: cgImage.height / 2)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(edge.redComponent, 0.8)
        XCTAssertLessThan(edge.greenComponent, 0.4)
        XCTAssertLessThan(edge.blueComponent, 0.4)
    }

    func testArrowCanBeSelectedAnywhereInsideItsMoveOutline() {
        let arrow = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)),
            color: .red
        )

        XCTAssertTrue(CaptureMarkupInteraction.hitTest(arrow, at: CGPoint(x: 0.5, y: 0.5)))
        XCTAssertTrue(CaptureMarkupInteraction.hitTest(arrow, at: CGPoint(x: 0.5, y: 0.7)))
        XCTAssertFalse(CaptureMarkupInteraction.hitTest(arrow, at: CGPoint(x: 0.1, y: 0.9)))
    }

    func testMovingArrowKeepsItInsideImage() throws {
        let arrow = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.7, y: 0.7), CGPoint(x: 0.9, y: 0.9)),
            color: .red
        )
        let moved = CaptureMarkupInteraction.translated(arrow, by: CGPoint(x: 0.5, y: 0.5))

        guard case .arrow(let start, let end) = moved.kind else {
            return XCTFail("Expected an arrow")
        }
        XCTAssertEqual(start.x, 0.8, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.8, accuracy: 0.0001)
        XCTAssertEqual(end.x, 1, accuracy: 0.0001)
        XCTAssertEqual(end.y, 1, accuracy: 0.0001)
    }

    func testSelectedArrowKeepsControlOnTheNextDragAnywhereOnCanvas() throws {
        let selected = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)),
            color: .red
        )
        let overlapping = CaptureMarkupAnnotation(
            kind: .rectangle(CGPoint(x: 0.3, y: 0.3), CGPoint(x: 0.7, y: 0.7)),
            color: .cyan
        )

        let match = CaptureMarkupInteraction.annotationToMove(
            in: [selected, overlapping],
            selectedID: selected.id,
            at: CGPoint(x: 0.95, y: 0.05)
        )

        XCTAssertEqual(match?.id, selected.id)
    }

    func testArrowEndpointHandlesChooseTheClosestEnd() {
        let arrow = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.2, y: 0.3), CGPoint(x: 0.8, y: 0.7)),
            color: .red
        )
        let canvas = CGSize(width: 1_000, height: 500)

        XCTAssertEqual(
            CaptureMarkupInteraction.dragTarget(
                for: arrow,
                at: CGPoint(x: 0.205, y: 0.305),
                canvasSize: canvas
            ),
            .arrowStart
        )
        XCTAssertEqual(
            CaptureMarkupInteraction.dragTarget(
                for: arrow,
                at: CGPoint(x: 0.795, y: 0.695),
                canvasSize: canvas
            ),
            .arrowEnd
        )
        XCTAssertEqual(
            CaptureMarkupInteraction.dragTarget(
                for: arrow,
                at: CGPoint(x: 0.5, y: 0.5),
                canvasSize: canvas
            ),
            .move
        )
    }

    func testDraggingArrowTipRotatesAndResizesAroundTail() throws {
        let arrow = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.2, y: 0.3), CGPoint(x: 0.8, y: 0.7)),
            color: .red
        )
        let adjusted = CaptureMarkupInteraction.adjusted(
            arrow,
            target: .arrowEnd,
            dragStart: CGPoint(x: 0.8, y: 0.7),
            current: CGPoint(x: 0.4, y: 0.1)
        )

        guard case .arrow(let start, let end) = adjusted.kind else {
            return XCTFail("Expected an arrow")
        }
        XCTAssertEqual(start.x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.3, accuracy: 0.0001)
        XCTAssertEqual(end.x, 0.4, accuracy: 0.0001)
        XCTAssertEqual(end.y, 0.1, accuracy: 0.0001)
    }

    // MARK: - Backgrounds

    func testBackgroundLayoutAddsPaddingOnEverySide() {
        let layout = CaptureBackgroundLayout(
            imageSize: CGSize(width: 200, height: 100),
            style: CaptureBackgroundStyle(padding: 50)
        )

        XCTAssertEqual(layout.outputSize, CGSize(width: 300, height: 200))
        XCTAssertEqual(layout.screenshotRect, CGRect(x: 50, y: 50, width: 200, height: 100))
    }

    func testPreviewLayoutScalesPaddingTogetherWithTheCapture() {
        let preview = CaptureBackgroundLayout(
            imageSize: CGSize(width: 200, height: 100),
            style: CaptureBackgroundStyle(padding: 50)
        ).fitted(toWidth: 600)

        XCTAssertEqual(preview.scale, 2)
        XCTAssertEqual(preview.compositionSize, CGSize(width: 600, height: 400))
        XCTAssertEqual(preview.screenshotFrame, CGRect(x: 100, y: 100, width: 400, height: 200))
    }

    func testPreviewLayoutShrinksToFitShortPanelsInsteadOfOverflowing() {
        let preview = CaptureBackgroundLayout(
            imageSize: CGSize(width: 1600, height: 900),
            style: CaptureBackgroundStyle(padding: 0)
        ).fitted(in: CGSize(width: 600, height: 200))

        XCTAssertEqual(preview.scale, 200.0 / 900, accuracy: 0.0001)
        XCTAssertEqual(preview.compositionSize.width, 1600.0 * 200 / 900, accuracy: 0.0001)
        XCTAssertEqual(preview.compositionSize.height, 200, accuracy: 0.0001)
    }

    func testPreviewLayoutKeepsWidthFitWhenThePanelIsTallEnough() {
        let preview = CaptureBackgroundLayout(
            imageSize: CGSize(width: 200, height: 100),
            style: CaptureBackgroundStyle(padding: 50)
        ).fitted(in: CGSize(width: 600, height: 1000))

        XCTAssertEqual(preview.scale, 2)
        XCTAssertEqual(preview.compositionSize, CGSize(width: 600, height: 400))
        XCTAssertEqual(preview.screenshotFrame, CGRect(x: 100, y: 100, width: 400, height: 200))
    }

    func testRenderedOutputGrowsByTwiceThePadding() throws {
        let image = try makeImage(width: 200, height: 100, fill: .white)
        let style = CaptureBackgroundStyle(padding: 40, fill: .solid(CaptureBackgroundColor(hex: 0x0000FF)))

        let rendered = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [], background: style))
        let bitmap = try bitmap(of: rendered)

        XCTAssertEqual(bitmap.pixelsWide, 280)
        XCTAssertEqual(bitmap.pixelsHigh, 180)
        XCTAssertEqual(rendered.size, NSSize(width: 280, height: 180))
    }

    func testAnnotationsMoveWithTheCaptureWhenPaddingIsAdded() throws {
        let image = try makeImage(width: 200, height: 100, fill: .white)
        let annotation = CaptureMarkupAnnotation(
            kind: .rectangle(CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.9, y: 0.9)),
            color: .red
        )
        let style = CaptureBackgroundStyle(
            padding: 40,
            cornerRadius: 0,
            shadow: false,
            fill: .solid(CaptureBackgroundColor(hex: 0x0000FF))
        )

        let rendered = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation], background: style))
        let bitmap = try bitmap(of: rendered)

        // The box's left edge sits at 10% of the capture, shifted right by the padding.
        let edge = try color(in: bitmap, x: 40 + 20, y: 40 + 50)
        XCTAssertGreaterThan(edge.redComponent, 0.8)
        XCTAssertLessThan(edge.blueComponent, 0.4)

        // The padding is pure backdrop, never markup.
        let margin = try color(in: bitmap, x: 20, y: 90)
        XCTAssertGreaterThan(margin.blueComponent, 0.8)
        XCTAssertLessThan(margin.redComponent, 0.2)

        // Inside the capture, away from the box, the screenshot shows through.
        let inside = try color(in: bitmap, x: 140, y: 90)
        XCTAssertGreaterThan(inside.redComponent, 0.9)
        XCTAssertGreaterThan(inside.greenComponent, 0.9)
        XCTAssertGreaterThan(inside.blueComponent, 0.9)
    }

    func testPlainBackgroundRendersByteForByteLikeBefore() throws {
        let image = try makeImage(width: 200, height: 100, fill: .white) { rect in
            NSColor.systemBlue.setFill()
            NSRect(x: 0, y: 0, width: rect.width / 2, height: rect.height).fill()
        }
        let annotation = CaptureMarkupAnnotation(
            kind: .arrow(CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)),
            color: .red
        )

        // The two-argument call is what every existing caller used.
        let legacy = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation]))
        let plain = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation], background: .plain))
        XCTAssertEqual(try pixels(of: legacy), try pixels(of: plain))
        XCTAssertEqual(try bitmap(of: plain).pixelsWide, 200)
        XCTAssertEqual(try bitmap(of: plain).pixelsHigh, 100)

        // A shadow with nothing to fall on is ignored rather than re-composited.
        let shadowOnly = CaptureBackgroundStyle(padding: 0, cornerRadius: 0, shadow: true, fill: .none)
        let shadowed = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation], background: shadowOnly))
        XCTAssertEqual(try pixels(of: shadowed), try pixels(of: plain))

        // And with no markup at all the output is the pre-background drawing sequence.
        let untouched = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [], background: .plain))
        XCTAssertEqual(try pixels(of: untouched), try legacyPixels(of: image))
    }

    func testPresetsRoundTripThroughCodable() throws {
        let presets = CaptureBackgroundStyle.presets
        XCTAssertEqual(presets.count, 6)
        XCTAssertEqual(presets.first?.style, .plain)
        XCTAssertEqual(Set(presets.map(\.name)).count, presets.count)

        for preset in presets {
            let data = try JSONEncoder().encode(preset.style)
            let decoded = try JSONDecoder().decode(CaptureBackgroundStyle.self, from: data)
            XCTAssertEqual(decoded, preset.style, preset.name)
        }
    }

    func testDecodingFillsInMissingKeysWithDefaults() throws {
        let data = try XCTUnwrap(#"{"padding": 20}"#.data(using: .utf8))
        let decoded = try JSONDecoder().decode(CaptureBackgroundStyle.self, from: data)

        XCTAssertEqual(decoded.padding, 20)
        XCTAssertEqual(decoded.cornerRadius, 12)
        XCTAssertTrue(decoded.shadow)
        XCTAssertEqual(decoded.fill, .none)
    }

    func testLastUsedStyleRoundTripsThroughUserDefaults() throws {
        let suite = "MyClickyTests.CaptureBackgroundStyle"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(CaptureBackgroundStyle.lastUsed(from: defaults), .plain)

        var sunset = try XCTUnwrap(CaptureBackgroundStyle.presets.first { $0.name == "Sunset" }).style
        sunset.padding = 72
        sunset.saveAsLastUsed(to: defaults)

        XCTAssertEqual(CaptureBackgroundStyle.lastUsed(from: defaults), sunset)
    }

    func testPlainStyleIsTheOnlyOneThatLeavesOutputAlone() {
        XCTAssertFalse(CaptureBackgroundStyle.plain.changesOutput)
        XCTAssertFalse(CaptureBackgroundStyle(padding: 0, cornerRadius: 0, shadow: true, fill: .none).changesOutput)
        XCTAssertTrue(CaptureBackgroundStyle(padding: 1, cornerRadius: 0, shadow: false, fill: .none).changesOutput)
        XCTAssertTrue(CaptureBackgroundStyle(padding: 0, cornerRadius: 4, shadow: false, fill: .none).changesOutput)
        XCTAssertTrue(CaptureBackgroundStyle(padding: 0, cornerRadius: 0, shadow: false,
                                             fill: .solid(CaptureBackgroundColor(hex: 0x000000))).changesOutput)
    }

    func testGradientLineRunsThroughTheCentreToTheEdges() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 100)

        let horizontal = CaptureBackgroundStyle.gradientLine(angle: 0, in: rect)
        XCTAssertEqual(horizontal.start.x, 0, accuracy: 0.0001)
        XCTAssertEqual(horizontal.start.y, 50, accuracy: 0.0001)
        XCTAssertEqual(horizontal.end.x, 200, accuracy: 0.0001)
        XCTAssertEqual(horizontal.end.y, 50, accuracy: 0.0001)

        let vertical = CaptureBackgroundStyle.gradientLine(angle: 90, in: rect)
        XCTAssertEqual(vertical.start.x, 100, accuracy: 0.0001)
        XCTAssertEqual(vertical.start.y, 0, accuracy: 0.0001)
        XCTAssertEqual(vertical.end.x, 100, accuracy: 0.0001)
        XCTAssertEqual(vertical.end.y, 100, accuracy: 0.0001)
    }

    func testSwitchingFillKindKeepsTheChosenColour() {
        let blue = CaptureBackgroundColor(hex: 0x0000FF)
        let solid = CaptureBackgroundStyle.Fill.solid(blue)

        guard case .gradient(let start, _, _) = solid.converted(to: .gradient) else {
            return XCTFail("Expected a gradient")
        }
        XCTAssertEqual(start, blue)
        XCTAssertEqual(solid.converted(to: .gradient).converted(to: .solid), solid)
        XCTAssertEqual(solid.converted(to: .none), .none)
    }

    // MARK: - Support

    func testHistoryRecordsUndoRedoAndClearsFutureOnNewEdit() {
        var history = CaptureMarkupHistory<Int>(limit: 50)
        history.record(previous: 0, current: 1)
        history.record(previous: 1, current: 2)

        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)

        let undone = history.undo(current: 2)
        XCTAssertEqual(undone, 1)
        XCTAssertTrue(history.canRedo)

        let redone = history.redo(current: 1)
        XCTAssertEqual(redone, 2)
        XCTAssertFalse(history.canRedo)

        history.record(previous: 2, current: 3)
        XCTAssertFalse(history.canRedo)
    }

    func testHistoryIgnoresNoOpRecord() {
        var history = CaptureMarkupHistory<Int>(limit: 50)
        history.record(previous: 1, current: 1)
        XCTAssertFalse(history.canUndo)
        XCTAssertFalse(history.canRedo)
    }

    func testCropMathCropsHalfImageAndRemapsPoint() {
        let crop = CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        let point = CGPoint(x: 0.75, y: 0.5)
        let remapped = CaptureCropMath.remapPoint(point, intoCrop: crop)
        XCTAssertEqual(remapped.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(remapped.y, 0.5, accuracy: 0.0001)
    }

    func testRemappingAnnotationsIntoCrop() {
        let crop = CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        let annotations = [
            CaptureMarkupAnnotation(kind: .arrow(CGPoint(x: 0.75, y: 0.25), CGPoint(x: 0.75, y: 0.75)), color: .red),
            CaptureMarkupAnnotation(kind: .rectangle(CGPoint(x: 0.6, y: 0.2), CGPoint(x: 0.9, y: 0.8)), color: .red),
            CaptureMarkupAnnotation(kind: .text("hi", CGPoint(x: 0.75, y: 0.5)), color: .red)
        ]
        let remapped = CaptureMarkupInteraction.remapping(annotations, intoCrop: crop)

        guard case .arrow(let aStart, let aEnd) = remapped[0].kind else {
            return XCTFail("Expected an arrow")
        }
        XCTAssertEqual(aStart.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(aStart.y, 0.25, accuracy: 0.0001)
        XCTAssertEqual(aEnd.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(aEnd.y, 0.75, accuracy: 0.0001)

        guard case .rectangle(let rStart, let rEnd) = remapped[1].kind else {
            return XCTFail("Expected a rectangle")
        }
        XCTAssertEqual(rStart.x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(rStart.y, 0.2, accuracy: 0.0001)
        XCTAssertEqual(rEnd.x, 0.8, accuracy: 0.0001)
        XCTAssertEqual(rEnd.y, 0.8, accuracy: 0.0001)

        guard case .text(let value, let location) = remapped[2].kind else {
            return XCTFail("Expected text")
        }
        XCTAssertEqual(value, "hi")
        XCTAssertEqual(location.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(location.y, 0.5, accuracy: 0.0001)
    }

    func testCropThenResetRestoresOriginalCoordinates() {
        let original = [
            CaptureMarkupAnnotation(kind: .rectangle(CGPoint(x: 0.3, y: 0.3), CGPoint(x: 0.5, y: 0.5)), color: .red)
        ]
        let crop = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let cropped = CaptureMarkupInteraction.remapping(original, intoCrop: crop)

        guard case .rectangle(let cStart, let cEnd) = cropped[0].kind else {
            return XCTFail("Expected a rectangle")
        }
        XCTAssertEqual(cStart.x, 0.1, accuracy: 1e-9)
        XCTAssertEqual(cStart.y, 0.1, accuracy: 1e-9)
        XCTAssertEqual(cEnd.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(cEnd.y, 0.5, accuracy: 1e-9)

        let restored = CaptureMarkupInteraction.uncropping(cropped, fromCrop: crop)
        guard case .rectangle(let rStart, let rEnd) = restored[0].kind else {
            return XCTFail("Expected a rectangle")
        }
        XCTAssertEqual(rStart.x, 0.3, accuracy: 1e-9)
        XCTAssertEqual(rStart.y, 0.3, accuracy: 1e-9)
        XCTAssertEqual(rEnd.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(rEnd.y, 0.5, accuracy: 1e-9)
    }

    func testTwoCropsThenOneResetRestoresOriginalCoordinates() {
        let original = [
            CaptureMarkupAnnotation(kind: .rectangle(CGPoint(x: 0.3, y: 0.3), CGPoint(x: 0.5, y: 0.5)), color: .red)
        ]
        let c1 = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let c2 = CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)
        let combined = CaptureMarkupInteraction.combinedCrop(c1, applying: c2)

        let afterFirst = CaptureMarkupInteraction.remapping(original, intoCrop: c1)
        let afterSecond = CaptureMarkupInteraction.remapping(afterFirst, intoCrop: c2)
        let restored = CaptureMarkupInteraction.uncropping(afterSecond, fromCrop: combined)

        guard case .rectangle(let rStart, let rEnd) = restored[0].kind else {
            return XCTFail("Expected a rectangle")
        }
        XCTAssertEqual(rStart.x, 0.3, accuracy: 1e-9)
        XCTAssertEqual(rStart.y, 0.3, accuracy: 1e-9)
        XCTAssertEqual(rEnd.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(rEnd.y, 0.5, accuracy: 1e-9)
    }

    func testRedactPixelBlockSize() {
        XCTAssertEqual(CaptureRedactRenderer.pixelBlockSize(width: 300, height: 40), 40)
        XCTAssertEqual(CaptureRedactRenderer.pixelBlockSize(width: 500, height: 16), 24)
        XCTAssertEqual(CaptureRedactRenderer.pixelBlockSize(width: 200, height: 120), 120)
    }

    func testPixellatedCGImageRedactsHighContrastRegion() throws {
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 100,
            pixelsHigh: 100,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let rect = NSRect(x: 0, y: 0, width: 100, height: 100)
        NSColor.white.setFill()
        rect.fill()
        NSColor.black.setFill()
        NSRect(x: 50, y: 0, width: 50, height: 100).fill()
        NSGraphicsContext.restoreGraphicsState()

        let source = try XCTUnwrap(rep.cgImage)
        let normalizedRect = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let pixelated = try XCTUnwrap(CaptureRedactRenderer.pixellatedCGImage(from: source, normalizedRect: normalizedRect))

        XCTAssertEqual(pixelated.width, 50)
        XCTAssertEqual(pixelated.height, 50)
    }

    func testRectangleCornerHandleDragResizesAroundOppositeCorner() {
        let rect = CaptureMarkupAnnotation(
            kind: .rectangle(CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)),
            color: .red
        )
        let adjusted = CaptureMarkupInteraction.adjusted(
            rect,
            target: .topLeft,
            dragStart: CGPoint(x: 0.2, y: 0.2),
            current: CGPoint(x: 0.1, y: 0.1)
        )
        guard case .rectangle(let start, let end) = adjusted.kind else {
            return XCTFail("Expected a rectangle")
        }
        XCTAssertEqual(start.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.1, accuracy: 0.0001)
        XCTAssertEqual(end.x, 0.8, accuracy: 0.0001)
        XCTAssertEqual(end.y, 0.8, accuracy: 0.0001)
    }

    func testEllipseCornerHandleDragResizesAroundOppositeCorner() {
        let ellipse = CaptureMarkupAnnotation(
            kind: .ellipse(CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)),
            color: .red
        )
        let adjusted = CaptureMarkupInteraction.adjusted(
            ellipse,
            target: .bottomRight,
            dragStart: CGPoint(x: 0.8, y: 0.8),
            current: CGPoint(x: 0.9, y: 0.9)
        )
        guard case .ellipse(let start, let end) = adjusted.kind else {
            return XCTFail("Expected an ellipse")
        }
        XCTAssertEqual(start.x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.2, accuracy: 0.0001)
        XCTAssertEqual(end.x, 0.9, accuracy: 0.0001)
        XCTAssertEqual(end.y, 0.9, accuracy: 0.0001)
    }

    func testNextStepNumberIncrementsPastExistingSteps() {
        let annotations = [
            CaptureMarkupAnnotation(kind: .step(1, CGPoint(x: 0.5, y: 0.5)), color: .red),
            CaptureMarkupAnnotation(kind: .step(3, CGPoint(x: 0.5, y: 0.5)), color: .red),
            CaptureMarkupAnnotation(kind: .rectangle(CGPoint(x: 0.1, y: 0.1), CGPoint(x: 0.2, y: 0.2)), color: .red)
        ]
        let next = CaptureMarkupAnnotation.nextStepNumber(in: annotations)
        XCTAssertEqual(next, 4)
    }

    func testRendererCropsImageWhenCropRectIsHalf() throws {
        let image = try makeImage(width: 200, height: 100, fill: .white)
        let cropRect = CGRect(x: 0, y: 0, width: 0.5, height: 1)
        let rendered = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [], background: .plain, cropRect: cropRect))
        let bitmap = try bitmap(of: rendered)
        XCTAssertEqual(bitmap.pixelsWide, 100)
        XCTAssertEqual(bitmap.pixelsHigh, 100)
    }

    func testRendererDrawsSolidRedactBox() throws {
        let image = try makeImage(width: 200, height: 100, fill: .white)
        let annotation = CaptureMarkupAnnotation(
            kind: .redact(CGPoint(x: 0.4, y: 0.4), CGPoint(x: 0.6, y: 0.6), .solid),
            color: .red
        )
        let rendered = try XCTUnwrap(CaptureMarkupRenderer.render(image: image, annotations: [annotation], background: .plain))
        let bitmap = try bitmap(of: rendered)
        let center = try color(in: bitmap, x: 100, y: 50)
        XCTAssertLessThan(center.redComponent, 0.1)
        XCTAssertLessThan(center.greenComponent, 0.1)
        XCTAssertLessThan(center.blueComponent, 0.1)
    }

    // MARK: - Helpers

    /// A capture with an exact pixel size. `NSImage.lockFocus` would pick up
    /// the screen's backing scale and make the numbers depend on the Mac.
    private func makeImage(
        width: Int,
        height: Int,
        fill: NSColor,
        extra: ((NSRect) -> Void)? = nil
    ) throws -> NSImage {
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        fill.setFill()
        rect.fill()
        extra?(rect)
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: rect.size)
        image.addRepresentation(rep)
        return image
    }

    private func bitmap(of image: NSImage) throws -> NSBitmapImageRep {
        try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
    }

    private func color(in bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> NSColor {
        try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
    }

    /// Every row's pixel bytes, skipping any row padding the allocator left uninitialised.
    private func pixels(of bitmap: NSBitmapImageRep) throws -> Data {
        let base = try XCTUnwrap(bitmap.bitmapData)
        let rowBytes = bitmap.pixelsWide * bitmap.bitsPerPixel / 8
        var data = Data(capacity: rowBytes * bitmap.pixelsHigh)
        for row in 0..<bitmap.pixelsHigh {
            data.append(base.advanced(by: row * bitmap.bytesPerRow), count: rowBytes)
        }
        return data
    }

    private func pixels(of image: NSImage) throws -> Data {
        try pixels(of: bitmap(of: image))
    }

    /// The drawing sequence the renderer used before backgrounds existed, for
    /// a capture with no markup: one bitmap, one high-interpolation draw.
    private func legacyPixels(of image: NSImage) throws -> Data {
        var sourceRect = CGRect(origin: .zero, size: image.size)
        let source = try XCTUnwrap(image.cgImage(forProposedRect: &sourceRect, context: nil, hints: nil))
        let size = NSSize(width: source.width, height: source.height)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: source.width,
            pixelsHigh: source.height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let graphics = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        graphics.imageInterpolation = .high
        NSImage(cgImage: source, size: size).draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return try pixels(of: bitmap)
    }
}
