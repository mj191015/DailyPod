//
//  DailyPodSettings.swift
//  AirPodsProMotion
//
//  설정 탭: 졸음 판단 기준(시간·횟수)을 사용자가 고른다. 값은 UserDefaults에 저장돼 앱을 껐다 켜도 남는다.
//

import SwiftUI

/// 사용자가 고를 수 있는 값. `DailyPodRules`가 이 값을 읽는다
enum DPSettings {
    static let windowKey = "dp.nodWindowMinutes"
    static let limitKey = "dp.nodLimit"
    static let windowRange = 1...5      // 분
    static let limitRange = 2...8       // 회
    static let defaultWindow = 2
    static let defaultLimit = 4

    /// 발표 시연용. 평소에는 꺼 둔다
    static let demoStillKey = "dp.demoStill10s"
    static let demoSpeakerKey = "dp.demoSpeaker"
    static var demoStill: Bool { UserDefaults.standard.bool(forKey: demoStillKey) }
    static var demoSpeaker: Bool { UserDefaults.standard.bool(forKey: demoSpeakerKey) }

    static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    static var nodWindowMinutes: Int {
        clamp(UserDefaults.standard.object(forKey: windowKey) as? Int ?? defaultWindow, windowRange)
    }

    static var nodLimit: Int {
        clamp(UserDefaults.standard.object(forKey: limitKey) as? Int ?? defaultLimit, limitRange)
    }
}

struct SettingsView: View {
    @AppStorage(DPSettings.windowKey) private var windowMinutes = DPSettings.defaultWindow
    @AppStorage(DPSettings.limitKey) private var limit = DPSettings.defaultLimit
    @AppStorage(DPSettings.demoStillKey) private var demoStill = false
    @AppStorage(DPSettings.demoSpeakerKey) private var demoSpeaker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DP.Space.xl) {
                Text("설정").font(.largeTitle.bold()).foregroundStyle(DP.textPrimary)

                VStack(alignment: .leading, spacing: DP.Space.s) {
                    Text("졸음 판단 기준").font(.footnote.weight(.semibold)).foregroundStyle(DP.textSecondary)
                        .textCase(.uppercase).padding(.leading, DP.Space.l)
                    Text("\(windowMinutes)분 안에 \(limit)번 꾸벅이면 졸음으로 판단해요.")
                        .font(.title3.weight(.medium)).foregroundStyle(DP.textPrimary)
                        .padding(.leading, DP.Space.l)
                }

                DPList {
                    stepperRow(title: "시간", value: "\(windowMinutes)분", showDivider: true,
                               minus: { windowMinutes = DPSettings.clamp(windowMinutes - 1, DPSettings.windowRange) },
                               plus: { windowMinutes = DPSettings.clamp(windowMinutes + 1, DPSettings.windowRange) })
                    stepperRow(title: "횟수", value: "\(limit)번", showDivider: false,
                               minus: { limit = DPSettings.clamp(limit - 1, DPSettings.limitRange) },
                               plus: { limit = DPSettings.clamp(limit + 1, DPSettings.limitRange) })
                }

                Text("바꾼 기준은 바로 적용돼요.")
                    .font(.footnote).foregroundStyle(DP.textSecondary).padding(.leading, DP.Space.l)

                Button("기본값으로 되돌리기") {
                    windowMinutes = DPSettings.defaultWindow
                    limit = DPSettings.defaultLimit
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(DP.accent).padding(.leading, DP.Space.l)

                VStack(alignment: .leading, spacing: DP.Space.s) {
                    Text("발표용").font(.footnote.weight(.semibold)).foregroundStyle(DP.textSecondary)
                        .textCase(.uppercase).padding(.leading, DP.Space.l)
                    DPList {
                        toggleRow(title: "미동 감지 10초", isOn: $demoStill, showDivider: true)
                        toggleRow(title: "알림 소리를 폰 스피커로", isOn: $demoSpeaker, showDivider: false)
                    }
                    Text("시연할 때만 켜 주세요. 평소에는 꺼 두세요.")
                        .font(.footnote).foregroundStyle(DP.textSecondary).padding(.leading, DP.Space.l)
                }
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
        }
    }

    private func toggleRow(title: String, isOn: Binding<Bool>, showDivider: Bool) -> some View {
        VStack(spacing: 0) {
            Toggle(title, isOn: isOn)
                .font(.body).foregroundStyle(DP.textPrimary)
                .tint(DP.accent)
                .padding(.horizontal, DP.Space.l).frame(minHeight: 60)
            if showDivider { Rectangle().fill(DP.divider).frame(height: 0.5).padding(.leading, DP.Space.l) }
        }
    }

    private func stepperRow(title: String, value: String, showDivider: Bool,
                            minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.body).foregroundStyle(DP.textPrimary)
                Spacer()
                Button(action: minus) {
                    Image(systemName: "minus").frame(width: 36, height: 36).background(DP.surfaceRaised, in: Circle())
                }
                .accessibilityLabel("\(title) 줄이기")
                Text(value).font(.dpMono(17, weight: .regular)).foregroundStyle(DP.textPrimary)
                    .frame(width: 56)
                Button(action: plus) {
                    Image(systemName: "plus").frame(width: 36, height: 36).background(DP.surfaceRaised, in: Circle())
                }
                .accessibilityLabel("\(title) 늘리기")
            }
            .foregroundStyle(DP.textPrimary)
            .padding(.horizontal, DP.Space.l).frame(minHeight: 60)
            if showDivider { Rectangle().fill(DP.divider).frame(height: 0.5).padding(.leading, DP.Space.l) }
        }
    }
}

#Preview("Settings") { SettingsView().background(DP.background) }
