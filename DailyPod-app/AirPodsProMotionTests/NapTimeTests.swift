//
//  NapTimeTests.swift
//  단위 테스트 대상: AirPodsProMotion/DailyPod/NapTime.swift (NapTime.clamp, formatClock)
//  쪽잠 시간은 1~60분만 허용하고, 화면에 보이는 시간은 MM:SS 형식이다.
//

import XCTest
@testable import AirPodsProMotion

final class NapTimeTests: XCTestCase {

    func test_범위_안의_시간은_그대로() {
        XCTAssertEqual(NapTime.clamp(20), 20)
        XCTAssertEqual(NapTime.clamp(1), 1)
        XCTAssertEqual(NapTime.clamp(60), 60)
    }

    func test_범위를_벗어나면_1과_60으로_맞춘다() {
        XCTAssertEqual(NapTime.clamp(0), 1)
        XCTAssertEqual(NapTime.clamp(-5), 1)
        XCTAssertEqual(NapTime.clamp(61), 60)
    }

    func test_입력창_글자를_분으로_바꾼다() {
        XCTAssertEqual(NapTime.clamp(text: "15"), 15)
        XCTAssertEqual(NapTime.clamp(text: "90"), 60)
    }

    func test_비었거나_숫자가_아니면_1분() {
        XCTAssertEqual(NapTime.clamp(text: ""), 1)
        XCTAssertEqual(NapTime.clamp(text: "abc"), 1)
    }

    func test_시간_표시는_MM_SS() {
        XCTAssertEqual(formatClock(75), "01:15")
        XCTAssertEqual(formatClock(0), "00:00")
        XCTAssertEqual(formatClock(59.9), "00:59")   // 소수는 버린다
    }

    func test_음수는_0으로_본다() {
        XCTAssertEqual(formatClock(-3), "00:00")
    }

    func test_시간_포함_표시는_HH_MM_SS() {
        XCTAssertEqual(formatClock(3725, hours: true), "01:02:05")
    }
}
