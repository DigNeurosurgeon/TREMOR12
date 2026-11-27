import XCTest
@testable import TREMOR12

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
}
