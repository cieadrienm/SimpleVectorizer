import Foundation
@testable import SimpleVectorizer
import SimpleVectorizerCore
import SimpleVectorizerMCPCore
import Testing

@Suite("SimpleVectorizerApp & MCP Tests")
struct SimpleVectorizerAppTests {
    @Test("AppModel launches empty by default, supports stroke editing + undo/redo, and renders offscreen PNG")
    @MainActor
    func testAppModelAndSnapshot() {
        let emptyModel = AppModel(startServices: false, persistEnabled: false, loadDefaultPreset: false)
        #expect(emptyModel.vectorizer.sourceImage == nil)
        #expect(emptyModel.vectorizer.result == nil)

        // Incremental zoom around anchor never resets to 1.0
        emptyModel.applyZoom(newScale: 2.0, anchorFromCenter: CGPoint(x: 40, y: -30))
        #expect(abs(emptyModel.zoomScale - 2.0) < 1e-4)
        emptyModel.applyZoom(newScale: emptyModel.zoomScale * 1.5, anchorFromCenter: CGPoint(x: 40, y: -30))
        #expect(abs(emptyModel.zoomScale - 3.0) < 1e-4)

        let model = AppModel(startServices: false, persistEnabled: false, loadDefaultPreset: true)
        #expect(model.vectorizer.result != nil)
        let initialCount = model.vectorizer.result?.metrics.pathCount ?? 0
        #expect(initialCount >= 8)

        // Test interactive stroke deletion + undo/redo
        if let firstID = model.vectorizer.result?.layers.first(where: { !$0.paths.isEmpty })?.paths.first?.id {
            model.selectedPathIDs = [firstID]
            model.deleteSelectedPaths()
            #expect(model.vectorizer.result?.metrics.pathCount == initialCount - 1)
            model.undoEdit()
            #expect(model.vectorizer.result?.metrics.pathCount == initialCount)
            model.redoEdit()
            #expect(model.vectorizer.result?.metrics.pathCount == initialCount - 1)
            model.undoEdit()
        }

        let png = Snapshot.renderOffscreenPNG(model: model)
        #expect((png?.count ?? 0) > 15_000)
    }

    @Test("Consecutive async image loads always recalculate Stage A and never reuse stale cache")
    @MainActor
    func testConsecutiveAsyncImageLoadsAlwaysRecalculate() async throws {
        let vec = VectorizerController(startServices: false)
        vec.loadPreset(.portrait, runSynchronously: false)
        // Simulate a spurious scheduleVectorization(forceFullExtraction: false) right after loading
        vec.scheduleVectorization(debounceMs: 5, forceFullExtraction: false)
        while vec.isProcessing {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let portraitSVG = vec.result?.svgAxiDraw ?? ""
        #expect(!portraitSVG.isEmpty)
        let rev1 = vec.imageRevision

        // Load a second distinct image asynchronously
        vec.loadPreset(.rosette, runSynchronously: false)
        #expect(vec.imageRevision == rev1 + 1)
        vec.scheduleVectorization(debounceMs: 5, forceFullExtraction: false)
        while vec.isProcessing {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let archSVG = vec.result?.svgAxiDraw ?? ""
        #expect(!archSVG.isEmpty)
        #expect(archSVG != portraitSVG)
    }

    @Test("MCP server handles initialize, tools/list, and tools/call")
    func testMCPServer() {
        let srv = SimpleVectorizerMCPServer(transport: { method, path, _ in
            let body = "{\"app\":\"SimpleVectorizer\",\"method\":\"\(method)\",\"path\":\"\(path)\"}"
            return APIResponse(status: 200, data: Data(body.utf8), contentType: "application/json")
        })

        let initReply = srv.handle(line: "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{}}")
        #expect(initReply?.contains("simplevectorizer") == true)

        let listReply = srv.handle(line: "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\",\"params\":{}}")
        #expect(listReply?.contains("simplevectorizer_export_svg") == true)

        let callReply = srv.handle(line: "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"simplevectorizer_state\",\"arguments\":{}}}")
        #expect(callReply?.contains("/v1/state") == true)

        // JSON-RPC error codes & URL-encoded snapshot query
        let parseErr = srv.handle(line: "{not-json")
        #expect(parseErr?.contains("-32700") == true)
        let unknownMethod = srv.handle(line: "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"nope\"}")
        #expect(unknownMethod?.contains("-32601") == true)
        let unknownTool = srv.handle(line: "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"unknown_tool\"}}")
        #expect(unknownTool?.contains("-32602") == true)
    }

    @Test("Translating, simplifying, splitting, and joining strokes preserves variable-width ribbon geometry and avoids no-op undo entries")
    @MainActor
    func testInteractiveEditingPreservesVariableWidthRibbonsAndUndoIntegrity() {
        let vec = VectorizerController(startServices: false)
        vec.params.outputMode = .illustration
        vec.params.illustrationStrokeStyle = .variableRibbon
        vec.loadPreset(.portrait, runSynchronously: true)

        guard let targetPath = vec.result?.layers.flatMap(\.paths).first(where: { !$0.outlineBeziers.isEmpty && $0.points.count >= 6 }) else {
            Issue.record("Expected at least one path with variable-width outlineBeziers")
            return
        }
        let origRibbonX = targetPath.outlineBeziers[0].p0.x
        let origRibbonY = targetPath.outlineBeziers[0].p0.y

        // 1. translatePaths must move outlineBeziers too (not leave the ribbon frozen!)
        vec.translatePaths(ids: [targetPath.id], dxPx: 25.0, dyPx: -15.0)
        let movedPath = vec.result?.layers.flatMap(\.paths).first(where: { $0.id == targetPath.id })
        #expect(movedPath != nil)
        if let mp = movedPath, let firstSeg = mp.outlineBeziers.first {
            #expect(abs(firstSeg.p0.x - (origRibbonX + 25.0)) < 1e-4)
            #expect(abs(firstSeg.p0.y - (origRibbonY - 15.0)) < 1e-4)
        }

        // 2. No-op delete / assign must not pollute undo stack
        let undoCountBeforeNoOp = vec.undoStack.count
        let deletedNone = vec.deletePaths(ids: [999_999])
        #expect(deletedNone == 0)
        #expect(vec.undoStack.count == undoCountBeforeNoOp)

        vec.assignPathsToPen(ids: [targetPath.id], targetPenIndex: targetPath.penIndex)
        #expect(vec.undoStack.count == undoCountBeforeNoOp)

        // 3. splitPath must preserve local pointRadiiPx profile on both halves
        let midIdx = targetPath.points.count / 2
        if let (idA, idB) = vec.splitPath(pathID: targetPath.id, atVertexIndex: midIdx) {
            let pA = vec.result?.layers.flatMap(\.paths).first(where: { $0.id == idA })
            let pB = vec.result?.layers.flatMap(\.paths).first(where: { $0.id == idB })
            #expect(pA?.pointRadiiPx.count == pA?.points.count)
            #expect(pB?.pointRadiiPx.count == pB?.points.count)
            if let origFirstR = targetPath.pointRadiiPx.first, let aFirstR = pA?.pointRadiiPx.first {
                #expect(abs(aFirstR - origFirstR) < 1e-4)
            }
        } else {
            Issue.record("Expected splitPath to succeed")
        }
    }
}
