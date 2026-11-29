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
}
