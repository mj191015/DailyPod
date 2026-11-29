//
//  MovementDetector.swift
//  AirPodsProMotion
//
//  추가 탐지의 "움직였는가" 판정 (순수 로직, 단위 테스트 대상).
//  가속도가 기준 이상이거나, 직전 값보다 자세(pitch)가 기준 이상 바뀌면 움직인 것으로 본다.
//

import Foundation

struct MovementDetector {
    let accelerationLimit: Double   // g
    let degreeLimit: Double
    private(set) var lastPitch: Double?

    init(accelerationLimit: Double = DailyPodRules.movementAcceleration,
         degreeLimit: Double = DailyPodRules.movementDegrees) {
        self.accelerationLimit = accelerationLimit
        self.degreeLimit = degreeLimit
    }

    /// 센서 값 하나를 넣고 움직였는지 돌려준다. 첫 값은 비교할 이전 값이 없어서 자세 변화는 0으로 본다.
    mutating func isMoving(pitch: Double, acceleration: Double) -> Bool {
        let turned = lastPitch.map { abs(pitch - $0) } ?? 0
        lastPitch = pitch
        return acceleration >= accelerationLimit || turned >= degreeLimit
    }

    mutating func reset() { lastPitch = nil }
}
