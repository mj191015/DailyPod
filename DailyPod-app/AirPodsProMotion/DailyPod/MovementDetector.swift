//
//  MovementDetector.swift
//  AirPodsProMotion
//
//  추가 탐지의 "움직였는가" 판정 (순수 로직, 단위 테스트 대상).
//  가속도가 기준 이상이거나, 비교 간격만큼 이전 값보다 자세(pitch)가 기준 이상 바뀌면 움직인 것으로 본다.
//

import Foundation

struct MovementDetector {
    /// AirPods 센서 값이 들어오는 간격 (약 50Hz). 비교 간격이 이 이하면 직전 값과 비교한다
    static let sampleInterval: TimeInterval = 0.02

    let accelerationLimit: Double   // g
    let degreeLimit: Double
    let compareInterval: TimeInterval
    /// 오래된 것부터. 비교에 쓸 수 있는 값만 남긴다
    private var history: [(time: Date, pitch: Double)] = []

    var lastPitch: Double? { history.last?.pitch }

    init(accelerationLimit: Double = DailyPodRules.movementAcceleration,
         degreeLimit: Double = DailyPodRules.movementDegrees,
         compareInterval: TimeInterval = DailyPodRules.movementCompareInterval) {
        self.accelerationLimit = accelerationLimit
        self.degreeLimit = degreeLimit
        self.compareInterval = compareInterval
    }

    /// 센서 값 하나를 넣고 움직였는지 돌려준다. 비교할 이전 값이 없으면 자세 변화는 0으로 본다.
    mutating func isMoving(pitch: Double, acceleration: Double, at time: Date = Date()) -> Bool {
        let turned = reference(at: time).map { abs(pitch - $0) } ?? 0
        history.append((time, pitch))
        return acceleration >= accelerationLimit || turned >= degreeLimit
    }

    mutating func reset() { history = [] }

    /// 비교 대상: 비교 간격 이상 지난 값 중 가장 최근 것
    private mutating func reference(at time: Date) -> Double? {
        // 센서 간격은 일정하지 않아서, 기본 간격에서는 시각을 따지지 않고 직전 값을 쓴다
        guard compareInterval > Self.sampleInterval else {
            let previous = lastPitch
            history = []
            return previous
        }
        // 값이 1초 넘게 끊겼다면(지난 추가 탐지 등) 예전 자세와는 비교하지 않는다
        if let last = history.last, time.timeIntervalSince(last.time) > 1 { history = [] }
        // 1ms는 시각 계산의 오차를 감안한 여유
        guard let index = history.lastIndex(where: { time.timeIntervalSince($0.time) >= compareInterval - 0.001 })
        else { return nil }
        history.removeFirst(index)
        return history.first?.pitch
    }
}
