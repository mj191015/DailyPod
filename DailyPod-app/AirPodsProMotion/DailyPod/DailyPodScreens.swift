//
//  DailyPodScreens.swift
//  AirPodsProMotion
//
//  Main / Monitor / Extra / Nap / Settings 화면.
//

import SwiftUI

// MARK: - 시작 (Main)

struct StartView: View {
    @Bindable var store: DailyPodStore
    @State private var starting = false

    private var perms: PermissionCenter { store.permissions }

    private func detail(_ state: PermissionState) -> String {
        switch state {
        case .granted: "허용됨"
        case .denied: "허용 안 됨"
        case .notDetermined: "확인 필요"
        }
    }

    private func tint(_ state: PermissionState) -> Color {
        switch state {
        case .granted: DP.success
        case .denied: DP.danger
        case .notDetermined: DP.textSecondary
        }
    }

    private func symbol(_ state: PermissionState) -> String {
        state == .granted ? "checkmark.circle.fill" : (state == .denied ? "xmark.circle.fill" : "circle")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("DailyPod").font(.system(size: 34, weight: .bold)).foregroundStyle(DP.textPrimary)
                Text("AirPods로 고개를 읽어서, 졸 때 깨워 드려요.")
                    .font(.system(size: 17)).foregroundStyle(DP.textSecondary)
            }

            Spacer(minLength: 24)

            Text("시작하기 전에").font(.system(size: 13, weight: .semibold)).foregroundStyle(DP.textSecondary)
                .textCase(.uppercase).padding(.bottom, 8).padding(.leading, 4)

            DPList {
                DPRow(title: "AirPods", detail: perms.airPodsAvailable ? "연결됨" : "연결 필요",
                      symbol: perms.airPodsAvailable ? "checkmark.circle.fill" : "circle",
                      tint: perms.airPodsAvailable ? DP.success : DP.textSecondary)
                DPRow(title: "모션 및 피트니스", detail: detail(perms.motion), symbol: symbol(perms.motion), tint: tint(perms.motion))
                DPRow(title: "알람", detail: detail(perms.alarm), symbol: symbol(perms.alarm), tint: tint(perms.alarm))
                DPRow(title: "위치", detail: detail(perms.location), symbol: symbol(perms.location), tint: tint(perms.location))
                DPRow(title: "알림", detail: detail(perms.notification), symbol: symbol(perms.notification),
                      tint: tint(perms.notification), last: true)
            }

            if perms.motion == .denied || perms.alarm == .denied || perms.location == .denied {
                Text("모션, 알람, 위치를 모두 허용해야 시작할 수 있어요.")
                    .font(.system(size: 13)).foregroundStyle(DP.textSecondary).padding(.top, 12).padding(.leading, 4)
                Button("설정에서 허용하기") { perms.openSettings() }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(DP.accent).padding(.top, 8).padding(.leading, 4)
            } else if perms.notification == .denied {
                Text("알림이 꺼져 있으면 AirPods가 빠졌을 때 폰으로 알려 드릴 수 없어요.\n설정 > DailyPod > 알림에서 '알림 허용'을 켜 주세요.")
                    .font(.system(size: 13)).foregroundStyle(DP.textSecondary).padding(.top, 12).padding(.leading, 4)
                Button("설정 열기") { perms.openSettings() }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(DP.accent).padding(.top, 8).padding(.leading, 4)
            }

            Spacer(minLength: 24)

            Button {
                starting = true
                Task {
                    await store.beginSession()
                    starting = false
                }
            } label: {
                Text("모니터링 시작")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(starting)
            .padding(.bottom, 72)
        }
        .padding(.horizontal, DP.sideMargin)
        .padding(.top, 56)
        .onAppear { perms.refresh() }
        .task { await perms.refreshNotification() }
    }
}

// MARK: - 실시간 모니터링 (Monitor)

struct MonitorView: View {
    @Bindable var store: DailyPodStore

    private var count: Int { min(store.nodCount, DailyPodRules.nodLimit) }

    private var statusText: String {
        let left = DailyPodRules.nodLimit - count
        if store.isCalibrating { return "정면을 바라봐 주세요 · \(store.calibrationSecondsLeft)초" }
        if count == 0 { return "깨어 있어요" }
        if left == 0 { return "졸음으로 판단했어요" }
        if left == 1 { return "한 번 더 꾸벅이면 알림이 울려요" }
        return "조금 졸린 것 같아요"
    }

    private var tint: Color {
        if count >= DailyPodRules.nodLimit { return DP.danger }
        if count >= 2 { return DP.warning }
        return .white
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("모니터링").font(.system(size: 34, weight: .bold)).foregroundStyle(DP.textPrimary)
                Spacer()
                Text(formatClock(store.monitoringElapsed, hours: true))
                    .font(.dpMono(15, weight: .regular)).foregroundStyle(DP.textSecondary)
            }

            Spacer(minLength: 0)

            ZStack {
                SegmentedRing(count: count, total: DailyPodRules.nodLimit, color: tint, lineWidth: 6)
                VStack(spacing: 2) {
                    Text("최근 \(DailyPodRules.nodWindowText) 꾸벅임")
                        .font(.system(size: 15)).foregroundStyle(DP.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(count)").font(.dpMono(96, weight: .thin)).foregroundStyle(tint)
                            .contentTransition(.numericText())
                        Text("/ \(DailyPodRules.nodLimit)").font(.dpMono(22, weight: .regular)).foregroundStyle(DP.textTertiary)
                    }
                }
            }
            .frame(width: 280, height: 280)
            .frame(maxWidth: .infinity)
            .animation(.easeOut(duration: 0.25), value: count)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("최근 \(DailyPodRules.nodWindowText) 꾸벅임")
            .accessibilityValue("\(count)회, 최대 \(DailyPodRules.nodLimit)회")

            Text(statusText).font(.system(size: 20, weight: .medium)).foregroundStyle(DP.textPrimary)
                .frame(maxWidth: .infinity).padding(.top, 28)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                Button { store.selectedTab = 1 } label: { Label("쪽잠 자기", systemImage: "moon") }
                    .buttonStyle(PrimaryButtonStyle())
                Button("모니터링 중지") { store.stopMonitoring() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, DP.sideMargin)
        .padding(.top, 24)
        .padding(.bottom, 16)
    }
}

// MARK: - 추가 탐지 (Extra)

struct ExtraView: View {
    @Bindable var store: DailyPodStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("추가 탐지").font(.system(size: 34, weight: .bold)).foregroundStyle(DP.textPrimary)
                    Text("\(Int(DailyPodRules.extraDetectionSeconds / 60))분 동안 더 지켜봐요. 이 사이에 다시 졸면 바로 스트레칭 미션이 시작돼요.")
                        .font(.system(size: 15)).foregroundStyle(DP.textSecondary)
                }

                ProgressRing(progress: 1 - store.extraRemaining / DailyPodRules.extraDetectionSeconds,
                             lineWidth: 6, track: DP.surfaceRaised, color: .white,
                             accessibilityLabel: "추가 탐지 진행") {
                    VStack(spacing: 4) {
                        Text("남은 시간").font(.system(size: 15)).foregroundStyle(DP.textSecondary)
                        Text(formatClock(store.extraRemaining)).font(.dpMono(60, weight: .thin)).foregroundStyle(DP.textPrimary)
                    }
                }
                .frame(width: 250, height: 250)
                .frame(maxWidth: .infinity)

                VStack(spacing: 0) {
                    HStack {
                        Text("꾸벅임").font(.system(size: 17)).foregroundStyle(DP.textPrimary)
                        Spacer()
                        Text("\(min(store.nodCount, DailyPodRules.nodLimit)) / \(DailyPodRules.nodLimit)")
                            .font(.dpMono(17, weight: .regular)).foregroundStyle(DP.textSecondary)
                    }
                    .padding(16)
                    Rectangle().fill(DP.divider).frame(height: 0.5).padding(.leading, 16)
                    VStack(spacing: 12) {
                        HStack {
                            Text("움직임 없음").font(.system(size: 17)).foregroundStyle(DP.textPrimary)
                            Spacer()
                            Text("\(formatClock(store.stillSeconds)) / \(formatClock(DailyPodRules.stillLimitSeconds))")
                                .font(.dpMono(17, weight: .regular)).foregroundStyle(DP.textSecondary)
                        }
                        ProgressBar(progress: store.stillSeconds / DailyPodRules.stillLimitSeconds, height: 3,
                                    track: DP.surfaceRaised, color: DP.warning)
                    }
                    .padding(16)
                }
                .background(DP.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.top, 24)
            .padding(.bottom, 100)
        }
    }
}

// MARK: - 쪽잠 (Nap)

struct NapView: View {
    @Bindable var store: DailyPodStore
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("쪽잠").font(.system(size: 34, weight: .bold)).foregroundStyle(DP.textPrimary)
                setup
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { text = "\(store.napMinutes)" }
        .onChange(of: store.napMinutes) { _, v in
            if !focused { text = "\(v)" }
        }
    }

    private var canStart: Bool { store.phase == .monitoring }

    /// 입력이 비었거나 범위를 벗어나면 1~60분으로 맞춘다
    private func commitText() {
        let v = Int(text) ?? DailyPodRules.napRange.lowerBound
        store.napMinutes = min(max(v, DailyPodRules.napRange.lowerBound), DailyPodRules.napRange.upperBound)
        text = "\(store.napMinutes)"
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                ForEach(DailyPodRules.napPresets, id: \.self) { minutes in
                    Button { store.napMinutes = minutes } label: {
                        Text("\(minutes)분")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(store.napMinutes == minutes ? Color.black : DP.textPrimary)
                            .background(store.napMinutes == minutes ? Color.white : DP.surface,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .accessibilityAddTraits(store.napMinutes == minutes ? .isSelected : [])
                }
            }

            HStack {
                Button {
                    store.napMinutes = max(DailyPodRules.napRange.lowerBound, store.napMinutes - DailyPodRules.napStep)
                } label: { Image(systemName: "minus").frame(width: 52, height: 52).background(DP.surfaceRaised, in: Circle()) }
                    .accessibilityLabel("1분 줄이기")
                Spacer()
                VStack(spacing: 2) {
                    TextField("", text: $text)
                        .font(.dpMono(64, weight: .thin)).foregroundStyle(DP.textPrimary)
                        .multilineTextAlignment(.center)
                        .keyboardType(.numberPad)
                        .focused($focused)
                        .frame(width: 120)
                        .accessibilityLabel("쪽잠 시간(분)")
                        .onChange(of: text) { _, new in
                            let digits = String(new.filter(\.isNumber).prefix(2))
                            if digits != new { text = digits }
                            if let v = Int(digits), DailyPodRules.napRange.contains(v) { store.napMinutes = v }
                        }
                        .onChange(of: focused) { _, isFocused in
                            if !isFocused { commitText() }
                        }
                        .toolbar {
                            ToolbarItemGroup(placement: .keyboard) {
                                Spacer()
                                Button("완료") { focused = false }
                            }
                        }
                    Text("분").font(.subheadline).foregroundStyle(DP.textSecondary)
                }
                Spacer()
                Button {
                    store.napMinutes = min(DailyPodRules.napRange.upperBound, store.napMinutes + DailyPodRules.napStep)
                } label: { Image(systemName: "plus").frame(width: 52, height: 52).background(DP.surfaceRaised, in: Circle()) }
                    .accessibilityLabel("1분 늘리기")
            }
            .font(.title3.weight(.semibold)).foregroundStyle(DP.textPrimary)
            .dpCard(radius: 16)

            Button { store.startNap() } label: { Text("\(store.napMinutes)분 쪽잠 시작") }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canStart)
                .opacity(canStart ? 1 : 0.4)
            if !canStart {
                Text("모니터링을 시작한 뒤에 쪽잠을 잘 수 있어요")
                    .font(.footnote).foregroundStyle(DP.textSecondary).frame(maxWidth: .infinity)
            }
        }
    }
}
