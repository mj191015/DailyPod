//
//  NodDetector.swift
//  AirPodsProMotion
//
//  꾸벅임 판정 로직 (센서·화면과 분리한 순수 로직이라 단위 테스트가 가능하다).
//  - NodDetector: 기준 자세보다 충분히 앞으로 숙였다가 돌아오면 꾸벅임 1회로 센다 (뒤·좌·우는 세지 않는다)
//  - NodWindow: 최근 일정 시간 안의 꾸벅임 횟수를 센다
//

import Foundation

struct NodDetector {
    /// 이 각도 이상 숙이면 "숙인 상태"가 된다
    let nodDegrees: Double
    /// 숙인 상태에서 이 각도 이내로 돌아오면 꾸벅임 1회
    let returnDegrees: Double
    private(set) var armed = false

    init(nodDegrees: Double = DailyPodRules.nodDegrees, returnDegrees: Double = DailyPodRules.nodReturnDegrees) {
        self.nodDegrees = nodDegrees
        self.returnDegrees = returnDegrees
    }

    /// 기준 자세 대비 앞으로 숙인 각도(`forward`, 앞이 +)를 넣는다.
    /// 꾸벅임 1회가 확정되는 순간에만 true를 돌려준다. 돌아오기까지의 시간은 제한하지 않는다.
    mutating func update(forward: Double) -> Bool {
        if forward >= nodDegrees {
            armed = true
        } else if armed && forward <= returnDegrees {
            reset()
            return true
        }
        return false
    }

    mutating func reset() { armed = false }
}

enum NodWindow {
    /// `now` 기준으로 `window`초 안에 들어오는 꾸벅임 시각만 남긴다
    static func recent(_ times: [Date], at now: Date, window: TimeInterval) -> [Date] {
        times.filter { now.timeIntervalSince($0) < window }
    }

    static func count(_ times: [Date], at now: Date, window: TimeInterval) -> Int {
        recent(times, at: now, window: window).count
    }

    /// 최근 `window`초 안에 `limit`회 이상이면 졸음으로 판단한다
    static func isDrowsy(_ times: [Date], at now: Date, window: TimeInterval, limit: Int) -> Bool {
        count(times, at: now, window: window) >= limit
    }
}
