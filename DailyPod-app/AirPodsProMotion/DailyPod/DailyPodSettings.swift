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

    private let presets: [(name: String, minutes: Int, count: Int)] = [
        ("빠르게", 1, 3), ("기본", 2, 4), ("여유 있게", 3, 5)
    ]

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

                HStack(spacing: DP.Space.m) {
                    ForEach(presets, id: \.name) { preset in
                        let selected = windowMinutes == preset.minutes && limit == preset.count
                        Button {
                            windowMinutes = preset.minutes
                            limit = preset.count
                        } label: {
                            Text(preset.name)
                                .font(.callout.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(selected ? Color.black : DP.textPrimary)
                                .background(selected ? Color.white : DP.surface,
                                            in: RoundedRectangle(cornerRadius: DP.radius, style: .continuous))
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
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
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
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
