import CoreMotion
import XCTest
@testable import TREMOR12

final class FakeAttitude: CMAttitude, @unchecked Sendable {
    override var roll: Double { 0.1 }
    override var pitch: Double { 0.2 }
    override var yaw: Double { 0.3 }
}

/// A CMDeviceMotion has no public initialiser with values; a bare `CMDeviceMotion()` crashes when its attitude is read.
final class FakeMotion: CMDeviceMotion, @unchecked Sendable {
    override var attitude: CMAttitude { FakeAttitude() }
    override var rotationRate: CMRotationRate { CMRotationRate(x: 1, y: 2, z: 3) }
    override var userAcceleration: CMAcceleration { CMAcceleration(x: 4, y: 5, z: 6) }
    override var gravity: CMAcceleration { CMAcceleration(x: 7, y: 8, z: 9) }
    override var timestamp: TimeInterval { 5 }
}

/// CoreMotion manager that delivers motion on the queue it is given, like the real one (the simulator has no sensor).
final class FakeManager: CMMotionManager, @unchecked Sendable {
    var available = true
    var deliver = true
    private(set) var handlerQueue: OperationQueue?
    private var timer: Timer?
    override var isDeviceMotionAvailable: Bool { available }
    override func startDeviceMotionUpdates(to queue: OperationQueue, withHandler handler: @escaping CMDeviceMotionHandler) {
        handlerQueue = queue
        guard deliver else { return }
        for _ in 0..<5 { queue.addOperation { handler(FakeMotion(), nil) } }
    }
    override func stopDeviceMotionUpdates() { handlerQueue?.cancelAllOperations() }
}

final class TREMOR12Tests: XCTestCase {
    func testHeaderMatchesRowOrder() {
        let cols = TremorSample.csvHeader.trimmingCharacters(in: .newlines).split(separator: ",").map(String.init)
        XCTAssertEqual(cols, ["timestamp2001_ms", "roll", "yaw", "pitch", "rotX", "rotY", "rotZ",
                              "accX", "accY", "accZ", "gravX", "gravY", "gravZ"])
        let s = TremorSample(roll: 1, yaw: 2, pitch: 3, rotX: 4, rotY: 5, rotZ: 6, accX: 7, accY: 8, accZ: 9,
                             gravX: 10, gravY: 11, gravZ: 12, timestamp2001ms: 100)
        let values = s.csvRow.trimmingCharacters(in: .newlines).split(separator: ",").map { Double($0)! }
        XCTAssertEqual(values, [100, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])   // roll, yaw, pitch order as in v1.1
        XCTAssertEqual(cols.count, values.count)
    }

    func testExampleFileFromPaperIsPitchYawSwapped() throws {
        // The 2016 example row: gravity tilt (-0.2635, -0.1228) matches roll -0.2688 and the value 0.1231 in column 4.
        // A flat phone has roll ~ gravX and pitch ~ gravY, so column 4 is pitch and column 3 (0.0164) is yaw.
        let roll = -0.268757911224372, col3 = 0.0164277500936863, col4 = 0.123094821247318
        let gravX = -0.263524949550629, gravY = -0.122784197330475
        XCTAssertEqual(roll, gravX, accuracy: 0.01)
        XCTAssertEqual(col4, -gravY, accuracy: 0.01)
        XCTAssertGreaterThan(abs(col3 + gravY), 0.1)
    }

    @MainActor func testCSVFileHasHeaderAndName() throws {
        let r = TremorRecorder()
        let url = try r.makeCSVFile(now: Date(timeIntervalSince1970: 0))
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(text, TremorSample.csvHeader)
        XCTAssertTrue(url.lastPathComponent.hasPrefix("TREMOR12_samples_19"))
    }

    /// CoreMotion calls the handler on a background queue. With a main-actor-isolated closure this traps under Swift 6.
    func testMotionHandlerRunsOffTheMainThread() {
        let store = TremorRecorder.makeStore()
        let handler = TremorRecorder.makeHandler(store: store, offset: 1000)
        let done = expectation(description: "handler called on a background queue")
        let queue = OperationQueue()
        queue.addOperation {
            XCTAssertFalse(Thread.isMainThread)
            handler(FakeMotion(), nil)
            handler(nil, nil)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(store.withLock { $0.count }, 1)
        XCTAssertEqual(store.withLock { $0[0].timestamp2001ms }, (1000 + 5) * 1000)
        XCTAssertEqual(store.withLock { $0[0] }.csvRow, "1005000.0,0.1,0.3,0.2,1.0,2.0,3.0,4.0,5.0,6.0,7.0,8.0,9.0\n")
    }

    /// The 1207 crash was in `start()` (closure written inside the @MainActor method). This runs the real path with a
    /// manager that calls the handler on the queue it was given, as CoreMotion does.
    @MainActor func testStartDeliversSamplesOnItsOwnQueueWithoutTrapping() async throws {
        let manager = FakeManager()
        let r = TremorRecorder(manager: manager)
        r.start()
        XCTAssertTrue(r.isRecording)
        try await Task.sleep(for: .milliseconds(300))
        r.stop()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(r.isRecording)
        XCTAssertEqual(r.sampleCount, 5)
        XCTAssertTrue(r.hasSamples)
        XCTAssertNotEqual(manager.handlerQueue, OperationQueue.main)
        r.deleteAll()
        XCTAssertEqual(r.sampleCount, 0)
    }

    @MainActor func testUnavailableSensorDoesNotStart() {
        let manager = FakeManager(); manager.available = false
        let r = TremorRecorder(manager: manager)
        r.start()
        XCTAssertFalse(r.isRecording)
        XCTAssertTrue(r.unavailable)
    }

    @MainActor func testSilentSensorStopsWithNoDataFlag() async throws {
        let manager = FakeManager(); manager.deliver = false
        let r = TremorRecorder(manager: manager)
        r.noDataTimeout = 0.4; r.refreshInterval = .milliseconds(100)
        r.start()
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertFalse(r.isRecording)
        XCTAssertTrue(r.noData)
        r.acknowledgeNoData()
        XCTAssertFalse(r.noData)
    }

    @MainActor func testTwoExportsInTheSameMinuteDoNotCollide() throws {
        let r = TremorRecorder(manager: FakeManager())
        let a = try r.makeCSVFile(now: Date(timeIntervalSince1970: 1000))
        let b = try r.makeCSVFile(now: Date(timeIntervalSince1970: 1030))
        XCTAssertNotEqual(a, b)
        TremorRecorder.removeExport(a); TremorRecorder.removeExport(b)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.path))
    }
}
