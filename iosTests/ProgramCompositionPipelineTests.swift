import XCTest
@testable import SMStudio

final class ProgramCompositionPipelineTests: XCTestCase {
    func testFitLayoutPreservesAspectRatioWithoutOverflow() {
        let landscape = CompositionLayout.fitRect(
            sourceWidth: 1920,
            sourceHeight: 1080
        )
        XCTAssertEqual(Int(landscape.width), CompositionLayout.outputWidth)
        XCTAssertEqual(Int(landscape.height), CompositionLayout.outputHeight)
        XCTAssertEqual(Int(landscape.minX), 0)
        XCTAssertEqual(Int(landscape.minY), 0)

        let portrait = CompositionLayout.fitRect(
            sourceWidth: 720,
            sourceHeight: 1280
        )
        XCTAssertGreaterThanOrEqual(portrait.minX, 0)
        XCTAssertLessThanOrEqual(portrait.maxX, CGFloat(CompositionLayout.outputWidth))
        XCTAssertGreaterThan(portrait.width, 0)
        XCTAssertEqual(Int(portrait.height), CompositionLayout.outputHeight)
    }

    func testPreviewSelectionAndProgramSelectionAreIndependent() {
        let remoteManager = RemoteCameraSourceManager()
        let pipeline = ProgramCompositionPipeline()
        let first = UUID()
        let second = UUID()

        remoteManager.connectionOpened(first)
        remoteManager.connectionOpened(second)
        let initial = expectation(description: "remote sources initialized")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            initial.fulfill()
        }
        wait(for: [initial], timeout: 1)

        remoteManager.select(remoteManager.sources[0])
        pipeline.select(.remote(second))

        XCTAssertEqual(remoteManager.selectedSourceID, first)
        XCTAssertEqual(pipeline.selectedProgramSource, .remote(second))
    }

    func testProgramSelectionFallsBackAfterSelectedRemoteDisconnects() {
        let manager = RemoteCameraSourceManager()
        let pipeline = ProgramCompositionPipeline()
        let first = UUID()
        let second = UUID()

        manager.connectionOpened(first)
        manager.connectionOpened(second)
        let initialized = expectation(description: "sources initialized")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            initialized.fulfill()
        }
        wait(for: [initialized], timeout: 1)

        pipeline.select(.remote(first))
        manager.connectionClosed(first)
        let disconnected = expectation(description: "source disconnected")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            pipeline.fallbackAfterRemoteDisconnection(manager.sources)
            disconnected.fulfill()
        }
        wait(for: [disconnected], timeout: 1)

        XCTAssertEqual(pipeline.selectedProgramSource, .remote(second))
    }

    func testInvalidSourceDimensionsUseSafeOutputRect() {
        let rect = CompositionLayout.fitRect(sourceWidth: 0, sourceHeight: 0)
        XCTAssertEqual(Int(rect.width), CompositionLayout.outputWidth)
        XCTAssertEqual(Int(rect.height), CompositionLayout.outputHeight)
    }

    func testCustomLayoutPositionsPersistAndClampToCanvas() {
        let pipeline = ProgramCompositionPipeline()
        let originalFrames = pipeline.customLayoutFrames
        let originalIndex = pipeline.customLayoutInputIndex
        defer {
            pipeline.setCustomLayoutFrames(originalFrames)
            pipeline.setCustomLayoutInputIndex(originalIndex)
        }

        var frames = originalFrames
        frames[1] = CGRect(x: 0.9, y: 0.9, width: 0.4, height: 0.4)
        pipeline.setCustomLayoutFrames(frames)
        pipeline.setCustomLayoutInputIndex(2)

        let restored = ProgramCompositionPipeline()
        XCTAssertEqual(restored.customLayoutFrames[1], CGRect(x: 0.6, y: 0.6, width: 0.4, height: 0.4))
        XCTAssertEqual(restored.customLayoutInputIndex, 2)
    }

    func testProgramTransitionSettingsPersistAndRejectInvalidValues() {
        let defaults = UserDefaults.standard
        let keys = [
            "smstudio.program.transition.enabled",
            "smstudio.program.transition.type",
            "smstudio.program.transition.duration-ms"
        ]
        let previousValues = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, previousValues) {
                if let value {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
        }

        let pipeline = ProgramCompositionPipeline()
        pipeline.setProgramTransition(enabled: true, type: 8, durationMs: 1_200)
        let restored = ProgramCompositionPipeline()
        XCTAssertTrue(restored.programTransitionEnabled)
        XCTAssertEqual(restored.programTransitionType, 8)
        XCTAssertEqual(restored.programTransitionDurationMs, 1_200)

        restored.setProgramTransition(enabled: true, type: 12, durationMs: 1_200)
        XCTAssertNotNil(restored.errorMessage)
        XCTAssertEqual(restored.programTransitionType, 8)
    }
}
