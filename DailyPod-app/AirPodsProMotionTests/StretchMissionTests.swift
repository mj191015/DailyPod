//
//  StretchMissionTests.swift
//  단위 테스트 대상: AirPodsProMotion/DailyPod/StretchMission.swift
//  (duration, pose(at:), stepText(at:), isRecenterWindow(at:), samples(hz:))
//  미션: 오른쪽 3초 → 정면 1.5초 → 왼쪽 3초 → 정면 1.5초
//

import XCTest
@testable import AirPodsProMotion

final class StretchMissionTests: XCTestCase {

    func test_전체_시간은_17초() {
        XCTAssertEqual(StretchMission.duration, 17, accuracy: 0.001)
    }

    func test_시작은_정면() {
        let pose = StretchMission.pose(at: 0)
        XCTAssertEqual(pose.roll, 0, accuracy: 0.001)
    }

    func test_오른쪽_유지_구간의_목표는_roll_0점5() {
        XCTAssertEqual(StretchMission.pose(at: 3).roll, 0.5, accuracy: 0.001)
    }

    func test_유지가_끝나고_다음_자세로_가는_중에는_선형으로_변한다() {
        // 5초에 유지가 끝나고 7초에 정면(0)에 도착하므로 6초는 중간값
        XCTAssertEqual(StretchMission.pose(at: 6).roll, 0.25, accuracy: 0.001)
    }

    func test_왼쪽_유지_구간의_목표는_roll_마이너스_0점5() {
        XCTAssertEqual(StretchMission.pose(at: 12).roll, -0.5, accuracy: 0.001)
    }

    func test_끝난_뒤에는_마지막_자세를_유지한다() {
        XCTAssertEqual(StretchMission.pose(at: 100).roll, 0, accuracy: 0.001)
    }

    func test_안내_문구는_이동_중에는_이름만_유지_중에는_남은_초를_붙인다() {
        XCTAssertEqual(StretchMission.stepText(at: 1), "오른쪽으로 기울이기")
        XCTAssertEqual(StretchMission.stepText(at: 3), "오른쪽으로 기울이기 2초")
    }

    func test_미션이_끝나면_완료() {
        XCTAssertEqual(StretchMission.stepText(at: 20), "완료")
    }

    func test_정면으로_돌아와_가만히_있는_구간에서만_재보정_가능() {
        XCTAssertFalse(StretchMission.isRecenterWindow(at: 3))      // 오른쪽 유지 중
        XCTAssertFalse(StretchMission.isRecenterWindow(at: 7.2))    // 막 도착해서 아직 안정화 전
        XCTAssertTrue(StretchMission.isRecenterWindow(at: 7.8))
    }

    func test_샘플_개수와_모양() {
        let samples = StretchMission.samples(hz: 10)
        XCTAssertEqual(samples.count, 171)                  // 17초 × 10Hz + 1
        XCTAssertTrue(samples.allSatisfy { $0.count == 3 }) // [pitch, roll, yaw]
    }
}
