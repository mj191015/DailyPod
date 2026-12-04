//
//  DailyPodSettings.swift
//  AirPodsProMotion
//
//  설정 탭: 졸음 판단 기준(시간·횟수)과 미동 시간을 사용자가 고른다. 값은 UserDefaults에 저장돼 앱을 껐다 켜도 남는다.
//

import SwiftUI

/// 사용자가 고를 수 있는 값. `DailyPodRules`가 이 값을 읽는다. 시간은 모두 초 단위
enum DPSettings {
    static let windowKey = "dp.nodWindowSeconds"
    /// 예전에 분 단위로 저장하던 키
    private static let legacyWindowMinutesKey = "dp.nodWindowMinutes"
    static let limitKey = "dp.nodLimit"
    static let stillKey = "dp.stillSeconds"

    static let windowRange = 10...600      // 10초~10분
    static let limitRange = 1...20         // 회
    static let stillRange = 10...899       // 10초~14분 59초. 추가 탐지 15분 안에 판정돼야 한다
    static let defaultWindow = 120
    static let defaultLimit = 4
    static let defaultStill = 600

    /// 발표 시연용. 평소에는 꺼 둔다
    static let demoSpeakerKey = "dp.demoSpeaker"
    static var demoSpeaker: Bool { UserDefaults.standard.bool(forKey: demoSpeakerKey) }

    static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// 다이얼에서 고른 분과 초
    static func duration(minutes: Int, seconds: Int, in range: ClosedRange<Int>) -> Int {
        clamp(minutes * 60 + seconds, range)
    }

    /// 직접 입력한 횟수. 비었거나 숫자가 아니면 이전 값
    static func limit(fromText text: String, current: Int) -> Int {
        clamp(Int(text) ?? current, limitRange)
    }

    /// "30초", "2분", "1분 30초"
    static func durationText(_ seconds: Int) -> String {
        let (m, s) = (seconds / 60, seconds % 60)
        if m == 0 { return "\(s)초" }
        return s == 0 ? "\(m)분" : "\(m)분 \(s)초"
    }

    /// 분 단위로 저장했던 졸음 판단 시간을 같은 시간의 초로 옮긴다
    static func migrate(_ defaults: UserDefaults = .standard) {
        guard let minutes = defaults.object(forKey: legacyWindowMinutesKey) as? Int else { return }
        if defaults.object(forKey: windowKey) == nil {
            defaults.set(clamp(minutes * 60, windowRange), forKey: windowKey)
        }
        defaults.removeObject(forKey: legacyWindowMinutesKey)
    }

    private static func stored(_ key: String, default value: Int, in range: ClosedRange<Int>) -> Int {
        clamp(UserDefaults.standard.object(forKey: key) as? Int ?? value, range)
    }

    static var nodWindowSeconds: Int { stored(windowKey, default: defaultWindow, in: windowRange) }
    static var nodLimit: Int { stored(limitKey, default: defaultLimit, in: limitRange) }
    static var stillSeconds: Int { stored(stillKey, default: defaultStill, in: stillRange) }
}

struct SettingsView: View {
    @AppStorage(DPSettings.windowKey) private var window = DPSettings.defaultWindow
    @AppStorage(DPSettings.limitKey) private var limit = DPSettings.defaultLimit
    @AppStorage(DPSettings.stillKey) private var still = DPSettings.defaultStill
    @AppStorage(DPSettings.demoSpeakerKey) private var demoSpeaker = false

    /// 다이얼이 펼쳐진 줄
    @State private var openDial: String?
    @State private var limitText = ""
    @FocusState private var limitFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DP.Space.xl) {
                Text("설정").font(.largeTitle.bold()).foregroundStyle(DP.textPrimary)

                VStack(alignment: .leading, spacing: DP.Space.s) {
                    sectionTitle("졸음 판단 기준")
                    Text("\(DPSettings.durationText(window)) 안에 \(limit)번 꾸벅이면 졸음으로 판단해요.")
                        .font(.title3.weight(.medium)).foregroundStyle(DP.textPrimary)
                        .padding(.leading, DP.Space.l)
                    Text("추가 탐지 중에는 \(DPSettings.durationText(still)) 동안 움직임이 없어도 졸음이에요.")
                        .font(.subheadline).foregroundStyle(DP.textSecondary)
                        .padding(.leading, DP.Space.l)
                }

                DPList {
                    dialRow(title: "시간", value: $window, range: DPSettings.windowRange)
                    limitRow
                    dialRow(title: "미동 감지", value: $still, range: DPSettings.stillRange, showDivider: false)
                }

                Text("바꾼 기준은 바로 적용돼요.")
                    .font(.footnote).foregroundStyle(DP.textSecondary).padding(.leading, DP.Space.l)

                Button("기본값으로 되돌리기") {
                    limitFocused = false
                    window = DPSettings.defaultWindow
                    limit = DPSettings.defaultLimit
                    still = DPSettings.defaultStill
                    limitText = "\(limit)"
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(DP.accent).padding(.leading, DP.Space.l)

                VStack(alignment: .leading, spacing: DP.Space.s) {
                    sectionTitle("발표용")
                    DPList {
                        Toggle("알림 소리를 폰 스피커로", isOn: $demoSpeaker)
                            .font(.body).foregroundStyle(DP.textPrimary)
                            .tint(DP.accent)
                            .padding(.horizontal, DP.Space.l).frame(minHeight: 60)
                    }
                    Text("시연할 때만 켜 주세요. 평소에는 꺼 두세요.")
                        .font(.footnote).foregroundStyle(DP.textSecondary).padding(.leading, DP.Space.l)
                }
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { limitText = "\(limit)" }
        .onDisappear { commitLimit() }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(DP.textSecondary)
            .textCase(.uppercase).padding(.leading, DP.Space.l)
    }

    private var divider: some View {
        Rectangle().fill(DP.divider).frame(height: 0.5).padding(.leading, DP.Space.l)
    }

    /// 누르면 아래에 분·초 다이얼이 펼쳐진다
    private func dialRow(title: String, value: Binding<Int>, range: ClosedRange<Int>, showDivider: Bool = true) -> some View {
        let open = openDial == title
        return VStack(spacing: 0) {
            Button {
                limitFocused = false
                withAnimation(.easeInOut(duration: 0.2)) { openDial = open ? nil : title }
            } label: {
                HStack {
                    Text(title).font(.body).foregroundStyle(DP.textPrimary)
                    Spacer()
                    Text(DPSettings.durationText(value.wrappedValue))
                        .font(.dpMono(17, weight: .regular))
                        .foregroundStyle(open ? DP.accent : DP.textPrimary)
                }
                .padding(.horizontal, DP.Space.l).frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "다이얼 닫기" : "다이얼 열기")

            if open {
                DurationDial(title: title, value: value, range: range)
                    .padding(.horizontal, DP.Space.l)
                doneButton("\(title) 설정 완료") {
                    withAnimation(.easeInOut(duration: 0.2)) { openDial = nil }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, DP.Space.l)
            }
            if showDivider { divider }
        }
    }

    private var limitRow: some View {
        VStack(spacing: 0) {
            HStack {
                Text("횟수").font(.body).foregroundStyle(DP.textPrimary)
                Spacer()
                TextField("\(limit)", text: $limitText)   // 입력 중에는 지금 값을 흐리게 보여 준다
                    .font(.dpMono(17, weight: .regular)).foregroundStyle(DP.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numberPad)
                    .focused($limitFocused)
                    .frame(width: 56)
                    .accessibilityLabel("꾸벅임 횟수")
                    .onChange(of: limitText) { _, new in
                        let digits = String(new.filter(\.isNumber).prefix(2))
                        if digits != new { limitText = digits }
                    }
                    // 누르면 비우고 새로 입력받는다. "완료"를 누르거나 벗어날 때 적용해서, 입력 중간 값은 쓰지 않는다
                    .onChange(of: limitFocused) { _, focused in
                        if focused { limitText = "" } else { commitLimit() }
                    }
                Text("번").font(.body).foregroundStyle(DP.textSecondary)
                if limitFocused {
                    // 숫자 키보드에는 완료 키가 없어서 줄 안에 둔다
                    doneButton("횟수 입력 완료") { limitFocused = false }
                        .padding(.leading, DP.Space.s)
                }
            }
            .padding(.horizontal, DP.Space.l).frame(minHeight: 60)
            divider
        }
    }

    private func doneButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button("완료", action: action)
            .font(.body.weight(.semibold)).foregroundStyle(DP.accent)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(label)
    }

    /// 입력이 비었거나 범위를 벗어나면 맞춘다
    private func commitLimit() {
        limit = DPSettings.limit(fromText: limitText, current: limit)
        limitText = "\(limit)"
    }
}

/// 분·초 다이얼. 범위를 벗어난 값을 고르면 다이얼도 보정된 값으로 돌아간다
private struct DurationDial: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    @State private var minutes: Int
    @State private var seconds: Int

    init(title: String, value: Binding<Int>, range: ClosedRange<Int>) {
        self.title = title
        _value = value
        self.range = range
        _minutes = State(initialValue: value.wrappedValue / 60)
        _seconds = State(initialValue: value.wrappedValue % 60)
    }

    var body: some View {
        HStack(spacing: 0) {
            wheel(selection: $minutes, values: 0...(range.upperBound / 60), unit: "분")
            wheel(selection: $seconds, values: 0...59, unit: "초")
        }
        .frame(height: 150)
        .onChange(of: minutes) { apply() }
        .onChange(of: seconds) { apply() }
        .onChange(of: value) { show(value) }   // "기본값으로 되돌리기"
    }

    private func apply() {
        value = DPSettings.duration(minutes: minutes, seconds: seconds, in: range)
        show(value)
    }

    private func show(_ total: Int) {
        withAnimation {
            minutes = total / 60
            seconds = total % 60
        }
    }

    private func wheel(selection: Binding<Int>, values: ClosedRange<Int>, unit: String) -> some View {
        Picker("\(title) \(unit)", selection: selection) {
            ForEach(Array(values), id: \.self) { Text("\($0)\(unit)").tag($0) }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

#Preview("Settings") { SettingsView().background(DP.background) }
