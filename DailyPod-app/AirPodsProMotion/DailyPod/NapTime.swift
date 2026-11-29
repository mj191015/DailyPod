//
//  NapTime.swift
//  AirPodsProMotion
//
//  쪽잠 시간 보정과 시간 표시 변환 (순수 로직, 단위 테스트 대상).
//

import Foundation

enum NapTime {
    static let range = 1...60

    /// 분 값을 1~60 사이로 맞춘다
    static func clamp(_ minutes: Int) -> Int {
        min(max(minutes, range.lowerBound), range.upperBound)
    }

    /// 입력창 글자를 분으로 바꾼다. 비었거나 숫자가 아니면 최솟값(1분)
    static func clamp(text: String) -> Int {
        clamp(Int(text) ?? range.lowerBound)
    }
}

/// 초를 "MM:SS"(hours가 true면 "HH:MM:SS")로 바꾼다. 음수는 0으로 본다
func formatClock(_ seconds: TimeInterval, hours: Bool = false) -> String {
    let s = max(0, Int(seconds.rounded(.down)))
    if hours {
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%02d:%02d", s / 60, s % 60)
}
