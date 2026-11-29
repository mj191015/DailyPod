//
//  NodDetector.swift
//  AirPodsProMotion
//
//  꾸벅임 판정 로직 (센서·화면과 분리한 순수 로직이라 단위 테스트가 가능하다).
//  - NodDetector: 기준 자세보다 충분히 기울었다가 돌아오면 꾸벅임 1회로 센다 (앞·뒤·오른쪽·왼쪽)
//  - NodWindow: 최근 일정 시간 안의 꾸벅임 횟수를 센다
//

import Foundation

/// 방향 번호: 0 앞, 1 뒤, 2 오른쪽, 3 왼쪽
struct NodDetector {
    /// 이 각도 이상 기울면 "기울어진 상태"가 된다
    let nodDegrees: Double
    /// 기울어진 상태에서 이 각도 이내로 돌아오면 꾸벅임 1회
    let returnDegrees: Double
    private(set) var armed = [false, false, false, false]

    init(nodDegrees: Double = DailyPodRules.nodDegrees, returnDegrees: Double = DailyPodRules.nodReturnDegrees) {
        self.nodDegrees = nodDegrees
        self.returnDegrees = returnDegrees
    }

    /// 기준 자세 대비 숙인 각도(`forward`, 앞이 +)와 오른쪽 기울기(`roll`, 오른쪽이 +)를 넣는다.
    /// 꾸벅임 1회가 확정되는 순간에만 true를 돌려준다.
    mutating func update(forward: Double, roll: Double) -> Bool {
        let tilts = [forward, -forward, roll, -roll]
        for i in tilts.indices {
            if tilts[i] >= nodDegrees {
                armed[i] = true
            } else if armed[i] && tilts[i] <= returnDegrees {
                reset()
                return true
            }
        }
        return false
    }

    mutating func reset() { armed = [false, false, false, false] }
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
