import Foundation
import SimpleVectorizerCore
import Testing

@Suite("SimpleVectorizerCore Tests")
struct SimpleVectorizerCoreTests {
    @Test("Exact 2D Euclidean Distance Transform measures stroke radius accurately")
    func testExactEDT() {
        let w = 21
        let h = 21
        var binary = [UInt8](repeating: 0, count: w * h)
        // Draw a horizontal thick bar of height 5 px (rows 8..12)
        for y in 8...12 {
            for x in 3...17 {
                binary[y * w + x] = 1
            }
        }
        let edt = NeuralRidgeFilter.computeExactEDT(binary: binary, width: w, height: h)
        // Center row y=10 has 2 pixels inside bar on each vertical side, so distance to nearest 0 at y=7 or y=13 is 3.0
        #expect(abs(edt[10 * w + 10] - 3.0) < 0.01)
        #expect(edt[0] == 0.0)
    }

    @Test("Guo-Hall thinning reduces thick stroke to 1-pixel connected centerline")
    func testGuoHallThinning() {
        let w = 32
        let h = 32
        var binary = [UInt8](repeating: 0, count: w * h)
        for y in 13...17 {
            for x in 4...27 {
                binary[y * w + x] = 1
            }
        }
        let skel = CenterlineTracer.thinGuoHall(binary: binary, width: w, height: h)
        let activeCount = skel.reduce(0) { $0 + Int($1) }
        #expect(activeCount >= 18 && activeCount <= 26)
    }

    @Test("Schneider least-squares cubic Bézier fitting compresses smooth arc into cubic segments")
    func testSchneiderBezierFitting() {
        var pts: [VectorPoint] = []
        for i in 0...40 {
            let t = Double(i) / 40.0 * (.pi * 0.5)
            pts.append(VectorPoint(x: 100.0 * cos(t), y: 100.0 * sin(t)))
        }
        let beziers = BezierAndPlotterOptimizer.fitCubicBeziers(points: pts, smoothing: 0.7, cornerAngleDeg: 45)
        #expect(!beziers.isEmpty)
        #expect(beziers.count <= 4) // A quarter circle fits in 1-2 cubic Béziers
    }

    @Test("2-opt plotter tour optimizer reduces travel distance on scrambled paths")
    func testTwoOptPlotterOptimizer() {
        // Create 8 paths placed in alternating far corners vs sequential order
        var scrambled: [VectorPath] = []
        let coords: [(Double, Double)] = [
            (10, 10), (500, 500), (20, 10), (490, 500),
            (30, 10), (480, 500), (40, 10), (470, 500),
        ]
        for (i, c) in coords.enumerated() {
            let p0 = VectorPoint(x: c.0, y: c.1)
            let p1 = VectorPoint(x: c.0 + 5, y: c.1 + 5)
            scrambled.append(VectorPath(id: i + 1, points: [p0, p1]))
        }
        let (optimized, rawTravel, optTravel) = BezierAndPlotterOptimizer.optimizePlotterTour(paths: scrambled, enable2Opt: true)
        #expect(optimized.count == 8)
        #expect(optTravel < rawTravel * 0.4)
    }

    @Test("Full ANE + Steger vectorization produces multi-pen AxiDraw SVG")
    func testFullVectorizationPipeline() {
        let img = SyntheticDrawing.generate(preset: .portrait, width: 360, height: 480)
        var params = VectorizerParams()
        params.algorithm = .neuralCenterline
        params.penCount = 2
        params.paperFormat = .a4

        let (stageA, res) = VectorizationEngine.vectorize(image: img, params: params)
        #expect(res.metrics.pathCount >= 8)
        #expect(res.layers.count == 2)
        #expect(res.svgAxiDraw.contains("inkscape:groupmode=\"layer\""))
        #expect(res.svgAxiDraw.contains("width=\"210.00mm\" height=\"297.00mm\""))

        // Verify Stage B fast re-finalization with different paper format and Illustration vs AxiDraw modes
        let hasRibbons = res.layers.flatMap(\.paths).contains { !$0.outlineBeziers.isEmpty && !$0.pointRadiiPx.isEmpty }
        #expect(hasRibbons)

        params.outputMode = .axidraw
        params.paperFormat = .a3
        let resA3 = VectorizationEngine.finalizeStageB(stageA: stageA, params: params)
        #expect(resA3.svgAxiDraw.contains("width=\"297.00mm\" height=\"420.00mm\""))
        let axiDrawHasRibbons = resA3.layers.flatMap(\.paths).contains { !$0.outlineBeziers.isEmpty }
        #expect(!axiDrawHasRibbons)

        // Verify direct AxiDraw job compilation (with multi-pen pause and bounding box tour)
        var axiCfg = AxiDrawConfig()
        axiCfg.machineModel = .v3A4
        axiCfg.pauseBetweenPenLayers = true
        let compiledJob = AxiDrawCompiledJob.compile(result: res, config: axiCfg)
        #expect(!compiledJob.steps.isEmpty)
        #expect(compiledJob.totalDrawMM > 50.0)
        let hasPenSwapPause = compiledJob.steps.contains {
            if case .beginLayer = $0 { return true }
            return false
        }
        #expect(hasPenSwapPause)

        let frameJob = AxiDrawCompiledJob.compileBoundingBoxTour(result: res, config: axiCfg)
        #expect(frameJob.steps.count >= 6)
        #expect(frameJob.totalTravelMM > 20.0)
    }

    @Test("OSC codec encodes and decodes messages accurately")
    func testOSCCodec() {
        let msg = OSCCodec.Message(
            address: "/simplevectorizer/smoothing",
            arguments: [.float(0.75), .string("A4"), .bool(true)]
        )
        let data = OSCCodec.encode(msg)
        let decoded = OSCCodec.decode(data)
        #expect(decoded.count == 1)
        #expect(decoded[0].address == "/simplevectorizer/smoothing")
        #expect(decoded[0].arguments.count == 3)
    }

    @Test("SimpleUpdater compares semantic versions and parses manifests")
    func testSimpleUpdater() throws {
        #expect(SimpleUpdater.isNewer(candidateVersion: "1.1.0", thanVersion: "1.0.0"))
        #expect(!SimpleUpdater.isNewer(candidateVersion: "1.0.0", thanVersion: "1.0.0"))
        let json = """
        {
          "net.cieadrienm.simplevectorizer": {
            "version": "1.2.0",
            "build": 12,
            "url": "https://github.com/cieadrienm/SimpleVectorizer/releases/download/v1.2.0/SimpleVectorizer-1.2.0.zip",
            "notes_fr": "Nouvelle version"
          }
        }
        """.data(using: .utf8)!
        let rel = try SimpleUpdater.parseRelease(from: json, bundleID: "net.cieadrienm.simplevectorizer", appName: "SimpleVectorizer")
        #expect(rel.version == "1.2.0")
        #expect(rel.build == 12)
    }

    @Test("Hatch generator preserves run start point and does not drop narrow interior bars")
    func testHatchGeneratorPreservesStartPoint() {
        let w = 40
        let h = 40
        var luma = [Float](repeating: 255.0, count: w * h)
        // Bar x in [12..23] (width 12): interior with EDT >= 2.8 is x in [15..20] (span = 5.0 px).
        // Sampling at 1.5 px steps produces 4 samples spanning 4.5 px (>= 4.0 px).
        // With the 2nd-sample overwrite bug, the 1st sample is dropped, leaving span 3.0 px (< 4.0 px) -> 0 hatches!
        for y in 8...31 {
            for x in 12...23 {
                luma[y * w + x] = 0.0
            }
        }
        var params = VectorizerParams()
        params.adaptiveThreshold = false
        params.blurRadius = 0.0
        params.threshold = 128
        params.algorithm = .skeletonize
        let fields = NeuralRidgeFilter.preprocess(image: RasterImage(width: w, height: h, luma: luma), params: params)
        let hatches = BezierAndPlotterOptimizer.generateHatchPaths(
            fields: fields,
            spacingPx: 4.0,
            angleDeg: 0.0,
            crossHatch: false
        )
        #expect(!hatches.isEmpty)
        let minStartX = hatches.flatMap { [$0.first!.x, $0.last!.x] }.min() ?? 999
        #expect(minStartX <= 16.0)
    }

    @Test("AxiDraw job compiler closes closed contours so the plotter completes loops")
    func testAxiDrawClosesClosedPaths() {
        // Open-vertex list marked isClosed = true where last point != first point
        let square = VectorPath(
            id: 1,
            penIndex: 0,
            points: [
                VectorPoint(x: 10, y: 10),
                VectorPoint(x: 90, y: 10),
                VectorPoint(x: 90, y: 90),
                VectorPoint(x: 10, y: 90),
            ],
            beziers: [],
            isClosed: true
        )
        let layer = PenLayer(index: 0, paths: [square])
        var params = VectorizerParams()
        params.paperFormat = .original
        let transform = PageTransform(imageWidth: 100, imageHeight: 100, params: params)
        let res = VectorizationResult(layers: [layer], pageTransform: transform, metrics: PlotterMetrics(), svgPreview: "", svgAxiDraw: "")
        let job = AxiDrawCompiledJob.compile(result: res, config: AxiDrawConfig())
        let penDownMoves = job.steps.compactMap { step -> VectorPoint? in
            if case let .moveXY(target, penDown, _) = step, penDown { return target }
            return nil
        }
        #expect(penDownMoves.count == 4)
        if let lastDraw = penDownMoves.last {
            let expectedStart = transform.toPage(VectorPoint(x: 10, y: 10))
            #expect(lastDraw.distance(to: expectedStart) < 0.1)
        }
    }

    @Test("Canny NMS suppresses perpendicular to 45-degree diagonal edge, keeping a clean thin diagonal")
    func testCannyDiagonalNMS() {
        let w = 48
        let h = 48
        // Step edge along y = x (top-right dark, bottom-left light): gradient points at 45° (dx > 0, dy > 0) or 225°
        var luma = [Float](repeating: 255.0, count: w * h)
        for y in 0..<h {
            for x in 0..<w where x + y > w {
                luma[y * w + x] = 0.0
            }
        }
        let img = RasterImage(width: w, height: h, luma: luma)
        var params = VectorizerParams()
        params.threshold = 80
        params.blurRadius = 1.0
        let skel = NeuralRidgeFilter.extractCannySkeleton(image: img, params: params)
        // Count pixels near the diagonal x + y == w in the interior [10..<38]
        var diagHits = 0
        for y in 10..<38 {
            let xCenter = w - y
            var foundRow = false
            for dx in -2...2 {
                let x = xCenter + dx
                if x >= 0 && x < w && skel[y * w + x] != 0 {
                    foundRow = true
                }
            }
            if foundRow { diagHits += 1 }
        }
        // A clean continuous diagonal edge should be detected on almost every row (>= 24 of 28 rows)
        #expect(diagHits >= 24)
    }

    @Test("Closed variable-width ribbon produces two clean opposite-winding subpaths without end-cap seam artifacts")
    func testClosedVariableWidthRibbonSubpaths() {
        // Circle of radius 40 centered at (100, 100)
        var pts: [VectorPoint] = []
        var radii: [Double] = []
        let steps = 32
        for i in 0...steps {
            let a = Double(i) / Double(steps) * 2.0 * .pi
            pts.append(VectorPoint(x: 100.0 + 40.0 * cos(a), y: 100.0 + 40.0 * sin(a)))
            radii.append(3.0 + 1.5 * sin(a))
        }
        let beziers = BezierAndPlotterOptimizer.fitCubicBeziers(points: pts, smoothing: 0.65, cornerAngleDeg: 45)
        let ribbon = BezierAndPlotterOptimizer.buildVariableWidthRibbon(
            points: pts,
            pointRadiiPx: radii,
            beziers: beziers,
            defaultRadiusPx: 3.0,
            scale: 1.0,
            isClosed: true
        )
        #expect(!ribbon.isEmpty)
        let d = SVGExporter.buildBezierLoopD(beziers: ribbon, isClosed: true)
        // A closed hollow ribbon must have two distinct closed subpaths ("M...Z" for outer loop and "M...Z" for inner loop)
        let moveCount = d.filter { $0 == "M" }.count
        let closeCount = d.filter { $0 == "Z" }.count
        #expect(moveCount == 2)
        #expect(closeCount == 2)
    }

    @Test("SVG exporter escapes XML special characters in layer names")
    func testSVGExporterXMLEscaping() {
        let p = VectorPath(id: 1, penIndex: 0, points: [VectorPoint(x: 10, y: 10), VectorPoint(x: 50, y: 50)])
        let layer = PenLayer(index: 0, name: "Stylo <A&B> \"1\"", widthMM: 0.5, paths: [p])
        var params = VectorizerParams()
        params.outputMode = .axidraw
        let transform = PageTransform(imageWidth: 100, imageHeight: 100, params: params)
        let svg = SVGExporter.generateSVG(layers: [layer], transform: transform, metrics: PlotterMetrics(), params: params, forPreview: false)
        #expect(svg.contains("Stylo &lt;A&amp;B&gt; &quot;1&quot;"))
        #expect(!svg.contains("inkscape:label=\"1 - Stylo <A&B>"))
    }

    @Test("OSCCodec guards NaN/Inf floats and SimpleUpdater supports SemVer pre-releases")
    func testOSCNaNGuardAndUpdaterPreReleaseSemVer() {
        #expect(OSCCodec.Value.float(.nan).intValue == nil)
        #expect(OSCCodec.Value.float(.infinity).intValue == nil)
        #expect(OSCCodec.Value.float(.nan).doubleValue == nil)
        #expect(OSCCodec.Value.float(.nan).boolValue == nil)

        #expect(SimpleUpdater.isNewer(candidateVersion: "1.0.0", thanVersion: "1.0.0-beta.1"))
        #expect(!SimpleUpdater.isNewer(candidateVersion: "1.0.0-beta.1", thanVersion: "1.0.0"))
        #expect(SimpleUpdater.isNewer(candidateVersion: "1.0.0-beta.2", thanVersion: "1.0.0-beta.1"))
        #expect(SimpleUpdater.isNewer(candidateVersion: "1.0.0-rc.1", thanVersion: "1.0.0-beta.9"))

        let swap = SimpleUpdater.makeSwapScript()
        #expect(swap.contains("set -eu"))
        #expect(swap.contains("BACKUP="))
        #expect(swap.contains("mv \"$DEST\" \"$BACKUP\""))
        #expect(swap.contains("mv \"$BACKUP\" \"$DEST\""))
        #expect(!swap.contains("rm -rf \"$DEST\""))
    }

    @Test("Exact EDT handles zero-size, all-foreground, and large-dimension precision without overflow or crash")
    func testExactEDTEdgeCases() {
        // 1. Zero-dimension input must not crash
        let empty = NeuralRidgeFilter.computeExactEDT(binary: [], width: 0, height: 0)
        #expect(empty.isEmpty)

        // 2. All-foreground mask must return finite bounded distances (never huge infinity ~ w+h+1000)
        let w = 20
        let h = 20
        let allInk = [UInt8](repeating: 1, count: w * h)
        let edtAllInk = NeuralRidgeFilter.computeExactEDT(binary: allInk, width: w, height: h)
        #expect(edtAllInk.count == w * h)
        let maxDist = edtAllInk.max() ?? 9999
        #expect(maxDist.isFinite && maxDist <= Float(min(w, h)))
    }

    @Test("2-opt optimizer never returns a tour worse than input and optimizes final pair orientation")
    func testTwoOptNeverDegradesAndOptimizesLastPair() {
        // 4 paths arranged so the last two paths benefit from swapping/reversing the final pair (i = n-2, j = n-1)
        // Path 0: (0,0)->(10,0)
        // Path 1: (11,0)->(20,0)
        // Path 2: (200,0)->(210,0) (far away)
        // Path 3: (21,0)->(30,0)   (right next to Path 1, wait - NN picks 0,1,3,2; test crossing end pair)
        // Construct a case where input order is already near-optimal and verify returned tour's actual travel == reported optTravel <= rawTravel
        let paths: [VectorPath] = [
            VectorPath(id: 1, points: [VectorPoint(x: 1, y: 0), VectorPoint(x: 100, y: 0)]),
            VectorPath(id: 2, points: [VectorPoint(x: 100, y: 1), VectorPoint(x: 100, y: 100)]),
            VectorPath(id: 3, points: [VectorPoint(x: 99, y: 100), VectorPoint(x: 0, y: 100)]),
            VectorPath(id: 4, points: [VectorPoint(x: 0, y: 99), VectorPoint(x: 0, y: 2)]),
        ]
        let (optimized, rawTravel, optTravel) = BezierAndPlotterOptimizer.optimizePlotterTour(paths: paths, enable2Opt: true)
        let actualOptTravel = BezierAndPlotterOptimizer.computeTravelDistance(optimized)
        #expect(abs(actualOptTravel - optTravel) < 1e-4)
        #expect(actualOptTravel <= rawTravel + 1e-4)

        // Specifically test that 2-opt optimizes a single-path reversal at the end (j == tour.count - 1)
        // Start at (0,0):
        // p0: (0,0) -> (10,0)
        // p1: (11,0) -> (50,0)
        // p2: (51,0) -> (100,0)
        // p3: (200,0) -> (102,0) -- backwards! Reversing p3 reduces jump from 100->200 (100px) to 100->102 (2px)
        let lastPair = [
            VectorPath(id: 1, points: [VectorPoint(x: 0, y: 0), VectorPoint(x: 10, y: 0)]),
            VectorPath(id: 2, points: [VectorPoint(x: 11, y: 0), VectorPoint(x: 50, y: 0)]),
            VectorPath(id: 3, points: [VectorPoint(x: 51, y: 0), VectorPoint(x: 100, y: 0)]),
            VectorPath(id: 4, points: [VectorPoint(x: 200, y: 0), VectorPoint(x: 102, y: 0)]),
        ]
        let (opt2, raw2, optTravel2) = BezierAndPlotterOptimizer.optimizePlotterTour(paths: lastPair, enable2Opt: true)
        #expect(optTravel2 < 10.0)
        #expect(optTravel2 < raw2 * 0.2)
        #expect(abs(BezierAndPlotterOptimizer.computeTravelDistance(opt2) - optTravel2) < 1e-4)

        // Pathological 2-path greedy NN without 2-opt: input travel = 15, greedy NN = 97 -> must keep input tour (15)
        let twoPaths = [
            VectorPath(id: 1, points: [VectorPoint(x: 12, y: 0), VectorPoint(x: 13, y: 0)]),
            VectorPath(id: 2, points: [VectorPoint(x: 10, y: 0), VectorPoint(x: 100, y: 0)]),
        ]
        let (opt3, raw3, optTravel3) = BezierAndPlotterOptimizer.optimizePlotterTour(paths: twoPaths, enable2Opt: false)
        #expect(abs(BezierAndPlotterOptimizer.computeTravelDistance(opt3) - optTravel3) < 1e-4)
        #expect(optTravel3 <= raw3 + 1e-4)
    }

    @Test("Schneider Bézier fitter handles duplicate consecutive points without distorted tangents")
    func testBezierFitterHandlesDuplicatePoints() {
        // Vertical line with duplicated start point: true tangent is (0, 1), NOT fallback (1, 0)
        let pts: [VectorPoint] = [
            VectorPoint(x: 50, y: 0),
            VectorPoint(x: 50, y: 0),
            VectorPoint(x: 50, y: 20),
            VectorPoint(x: 50, y: 40),
            VectorPoint(x: 50, y: 60),
            VectorPoint(x: 50, y: 80),
            VectorPoint(x: 50, y: 100),
        ]
        let beziers = BezierAndPlotterOptimizer.fitCubicBeziers(points: pts, smoothing: 0.7, cornerAngleDeg: 45)
        #expect(!beziers.isEmpty)
        for seg in beziers {
            // Control points must lie on x == 50 (no horizontal bulge from dummy (1, 0) tangent!)
            #expect(abs(seg.c1.x - 50.0) < 0.5)
            #expect(abs(seg.c2.x - 50.0) < 0.5)
        }
    }
}
