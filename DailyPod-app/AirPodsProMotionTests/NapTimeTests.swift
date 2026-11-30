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

/// 단위 테스트 대상: DailyPod/DailyPodSettings.swift의 범위 보정, 시간 문구, 저장값 이전
final class DPSettingsTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "DPSettingsTests"

    override func setUp() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func test_범위와_기본값() {
        XCTAssertEqual(DPSettings.windowRange, 10...600)
        XCTAssertEqual(DPSettings.defaultWindow, 120)
        XCTAssertEqual(DPSettings.limitRange, 1...20)
        XCTAssertEqual(DPSettings.defaultLimit, 4)
        XCTAssertEqual(DPSettings.stillRange, 10...899)    // 14분 59초까지
        XCTAssertEqual(DPSettings.defaultStill, 600)
    }

    func test_다이얼의_분과_초를_범위_안의_초로_바꾼다() {
        XCTAssertEqual(DPSettings.duration(minutes: 1, seconds: 30, in: DPSettings.windowRange), 90)
        XCTAssertEqual(DPSettings.duration(minutes: 0, seconds: 0, in: DPSettings.windowRange), 10)
        XCTAssertEqual(DPSettings.duration(minutes: 10, seconds: 30, in: DPSettings.windowRange), 600)
        XCTAssertEqual(DPSettings.duration(minutes: 14, seconds: 59, in: DPSettings.stillRange), 899)
    }

    func test_횟수_입력은_범위로_맞추고_비어_있으면_이전_값() {
        XCTAssertEqual(DPSettings.limit(fromText: "7", current: 4), 7)
        XCTAssertEqual(DPSettings.limit(fromText: "0", current: 4), 1)
        XCTAssertEqual(DPSettings.limit(fromText: "25", current: 4), 20)
        XCTAssertEqual(DPSettings.limit(fromText: "", current: 6), 6)
    }

    func test_시간_문구() {
        XCTAssertEqual(DPSettings.durationText(30), "30초")
        XCTAssertEqual(DPSettings.durationText(120), "2분")
        XCTAssertEqual(DPSettings.durationText(90), "1분 30초")
    }

    func test_분으로_저장한_값은_같은_시간의_초로_옮긴다() {
        defaults.set(3, forKey: "dp.nodWindowMinutes")
        DPSettings.migrate(defaults)
        XCTAssertEqual(defaults.integer(forKey: DPSettings.windowKey), 180)
        XCTAssertNil(defaults.object(forKey: "dp.nodWindowMinutes"))
    }

    func test_이미_초로_저장한_값은_덮어쓰지_않는다() {
        defaults.set(3, forKey: "dp.nodWindowMinutes")
        defaults.set(45, forKey: DPSettings.windowKey)
        DPSettings.migrate(defaults)
        XCTAssertEqual(defaults.integer(forKey: DPSettings.windowKey), 45)
    }

    func test_저장한_적이_없으면_아무것도_쓰지_않는다() {
        DPSettings.migrate(defaults)
        XCTAssertNil(defaults.object(forKey: DPSettings.windowKey))
    }
}
