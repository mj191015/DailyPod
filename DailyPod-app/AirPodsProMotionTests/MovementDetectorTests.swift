//
//  MovementDetectorTests.swift
//  단위 테스트 대상: AirPodsProMotion/DailyPod/MovementDetector.swift (MovementDetector.isMoving)
//  추가 탐지에서 "움직임 없음 시간"을 0으로 돌릴지 정하는 판정이다.
//

import XCTest
@testable import AirPodsProMotion

final class MovementDetectorTests: XCTestCase {

    func test_첫_값은_자세_변화가_없는_것으로_본다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        XCTAssertFalse(detector.isMoving(pitch: 30, acceleration: 0.0))
    }

    func test_가속도가_기준_이상이면_움직임() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        XCTAssertTrue(detector.isMoving(pitch: 0, acceleration: 0.06))
    }

    func test_가속도가_기준_미만이고_자세도_그대로면_움직임_없음() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        _ = detector.isMoving(pitch: 0, acceleration: 0)
        XCTAssertFalse(detector.isMoving(pitch: 1, acceleration: 0.02))
    }

    func test_자세가_6도_이상_바뀌면_움직임() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        _ = detector.isMoving(pitch: 0, acceleration: 0)
        XCTAssertTrue(detector.isMoving(pitch: 7, acceleration: 0))
    }

    func test_자세_변화는_직전_값과_비교한다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        _ = detector.isMoving(pitch: 0, acceleration: 0)
        XCTAssertFalse(detector.isMoving(pitch: 4, acceleration: 0))   // 0 → 4
        XCTAssertFalse(detector.isMoving(pitch: 8, acceleration: 0))   // 4 → 8 (직전 대비 4도)
    }

    func test_초기화하면_이전_값을_잊는다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        _ = detector.isMoving(pitch: 0, acceleration: 0)
        detector.reset()
        XCTAssertNil(detector.lastPitch)
        XCTAssertFalse(detector.isMoving(pitch: 50, acceleration: 0))
    }

    // MARK: 비교 간격

    /// 20ms마다 1도씩 천천히 숙인다. 움직였다고 판정한 적이 있으면 true
    private func movesWhileTurningSlowly(interval: TimeInterval) -> Bool {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6, compareInterval: interval)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var moved = false
        for i in 0..<100 {
            if detector.isMoving(pitch: Double(i), acceleration: 0, at: start + Double(i) * 0.02) { moved = true }
        }
        return moved
    }

    func test_기본_비교_간격은_20ms() {
        XCTAssertEqual(DailyPodRules.movementCompareInterval, 0.02)
        XCTAssertEqual(MovementDetector().compareInterval, 0.02)
    }

    func test_기본_간격에서는_천천히_숙이면_움직임이_아니다() {
        XCTAssertFalse(movesWhileTurningSlowly(interval: 0.02))     // 직전 값과 1도 차이
    }

    func test_간격을_늘리면_그만큼_이전_자세와_비교한다() {
        XCTAssertTrue(movesWhileTurningSlowly(interval: 1))         // 1초 전과 약 50도 차이
        XCTAssertFalse(movesWhileTurningSlowly(interval: 0.1))      // 0.1초 전과 5도 차이
    }

    func test_기본_간격에서는_센서_간격이_짧아도_직전_값과_비교한다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        _ = detector.isMoving(pitch: 0, acceleration: 0, at: start)
        XCTAssertTrue(detector.isMoving(pitch: 7, acceleration: 0, at: start + 0.001))
    }

    func test_늘린_간격만큼_지난_값이_없으면_움직임이_아니다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6, compareInterval: 1)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        _ = detector.isMoving(pitch: 0, acceleration: 0, at: start)
        XCTAssertFalse(detector.isMoving(pitch: 20, acceleration: 0, at: start + 0.5))
        XCTAssertTrue(detector.isMoving(pitch: 20, acceleration: 0, at: start + 1))    // 1초 전은 0도
    }

    func test_늘린_간격에서_값이_끊겼다_오면_예전_자세와_비교하지_않는다() {
        var detector = MovementDetector(accelerationLimit: 0.06, degreeLimit: 6, compareInterval: 1)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        _ = detector.isMoving(pitch: 0, acceleration: 0, at: start)
        XCTAssertFalse(detector.isMoving(pitch: 30, acceleration: 0, at: start + 60))
        XCTAssertFalse(detector.isMoving(pitch: 30, acceleration: 0, at: start + 60.5))
    }
}
