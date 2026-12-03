//
//  NodDetectorTests.swift
//  단위 테스트 대상: AirPodsProMotion/DailyPod/NodDetector.swift (NodDetector.update, NodWindow)
//
//  테스트 규칙: 클래스는 XCTestCase를 상속하고, 함수 이름은 test로 시작한다.
//  결과는 XCTAssert...(실제값, 예상값)으로 판별한다.
//

import XCTest
@testable import AirPodsProMotion

final class NodDetectorTests: XCTestCase {

    // 기준: 18도 이상 기울었다가 8도 이내로 돌아오면 1회

    func test_앞으로_충분히_숙였다_돌아오면_1회() {
        var detector = NodDetector(nodDegrees: 18, returnDegrees: 8)
        XCTAssertFalse(detector.update(forward: 20, roll: 0))   // 숙이는 중에는 아직 세지 않는다
        XCTAssertTrue(detector.update(forward: 5, roll: 0))     // 돌아오는 순간 1회
    }

    func test_기준에_못_미치게_숙이면_세지_않는다() {
        var detector = NodDetector(nodDegrees: 18, returnDegrees: 8)
        XCTAssertFalse(detector.update(forward: 17, roll: 0))
        XCTAssertFalse(detector.update(forward: 0, roll: 0))
    }

    func test_숙인_뒤_충분히_돌아오지_않으면_세지_않는다() {
        var detector = NodDetector(nodDegrees: 18, returnDegrees: 8)
        XCTAssertFalse(detector.update(forward: 20, roll: 0))
        XCTAssertFalse(detector.update(forward: 10, roll: 0))   // 8도 이내가 아니다
        XCTAssertTrue(detector.update(forward: 7, roll: 0))     // 이제 돌아왔다
    }

    func test_뒤로_젖혀도_1회() {
        var detector = NodDetector()
        XCTAssertFalse(detector.update(forward: -20, roll: 0))
        XCTAssertTrue(detector.update(forward: 0, roll: 0))
    }

    func test_오른쪽과_왼쪽으로_기울여도_각각_1회() {
        var right = NodDetector()
        XCTAssertFalse(right.update(forward: 0, roll: 25))
        XCTAssertTrue(right.update(forward: 0, roll: 0))

        var left = NodDetector()
        XCTAssertFalse(left.update(forward: 0, roll: -25))
        XCTAssertTrue(left.update(forward: 0, roll: 0))
    }

    func test_떨림으로_중복_집계하지_않는다() {
        var detector = NodDetector()
        var count = 0
        // 20도(숙임) → 12도(아직 안 돌아옴) → 20도(떨림) → 5도(돌아옴)
        for forward in [20.0, 12.0, 20.0, 5.0] {
            if detector.update(forward: forward, roll: 0) { count += 1 }
        }
        XCTAssertEqual(count, 1)
    }

    func test_대각선으로_기울였다_돌아와도_1회만() {
        var detector = NodDetector()
        var count = 0
        for (forward, roll) in [(20.0, 20.0), (0.0, 0.0), (0.0, 0.0)] {
            if detector.update(forward: forward, roll: roll) { count += 1 }
        }
        XCTAssertEqual(count, 1)
    }

    // MARK: 최근 2분 안의 횟수

    func test_범위_안의_꾸벅임만_센다() {
        let now = Date()
        let times = [now.addingTimeInterval(-10), now.addingTimeInterval(-119), now.addingTimeInterval(-121)]
        XCTAssertEqual(NodWindow.count(times, at: now, window: 120), 2)   // 121초 전 기록은 제외
    }

    func test_2분_안에_4회면_졸음() {
        let now = Date()
        let four = (0..<4).map { now.addingTimeInterval(-Double($0) * 20) }
        XCTAssertTrue(NodWindow.isDrowsy(four, at: now, window: 120, limit: 4))
        XCTAssertFalse(NodWindow.isDrowsy(Array(four.prefix(3)), at: now, window: 120, limit: 4))
    }

    func test_4회여도_하나가_2분을_넘으면_졸음이_아니다() {
        let now = Date()
        let times = [now.addingTimeInterval(-5), now.addingTimeInterval(-30), now.addingTimeInterval(-60), now.addingTimeInterval(-130)]
        XCTAssertFalse(NodWindow.isDrowsy(times, at: now, window: 120, limit: 4))
    }
}
