//
//  DailyPodRootView.swift
//  AirPodsProMotion
//
//  탭(모니터링 / 쪽잠 / 설정)과 전체 화면 알림을 묶는 루트.
//

import SwiftUI

struct DailyPodRootView: View {
    @State private var store = DailyPodStore()
    @State private var showIntro: Bool

    init() {
        _showIntro = State(initialValue: Self.shouldShowIntro)
    }

    /// 소개 화면은 첫 실행 때 한 번만 보여 준다 (개발 중에는 실행 인자 `-dp-intro`로 다시 볼 수 있다)
    private static var shouldShowIntro: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-dp-intro") { return true }
        #endif
        return !UserDefaults.standard.bool(forKey: "dp.didShowIntro")
    }

    var body: some View {
        TabView(selection: $store.selectedTab) {
            Tab("모니터링", systemImage: "waveform.path.ecg", value: 0) {
                screen { monitoringTab }
            }
            Tab("쪽잠", systemImage: "moon", value: 1) {
                screen { NapView(store: store) }
            }
            Tab("설정", systemImage: "slider.horizontal.3", value: 2) {
                screen { SettingsView() }
            }
        }
        .overlay { AirPodsWarning(store: store) }
        .tint(.white)
        .preferredColorScheme(.dark)
        .sensoryFeedback(trigger: store.phase) { _, new in
            switch new {
            case .alert1: .warning
            case .mission: .impact(weight: .medium)
            case .missionDone: .success
            default: nil
            }
        }
        .sensoryFeedback(.selection, trigger: store.missionStepIndex)
        .fullScreenCover(isPresented: Binding(get: { store.phase.isFullScreen }, set: { _ in })) {
            Group {
                switch store.phase {
                case .napping: NapCountdownView(store: store).transition(.opacity)
                case .alert1, .gap: Alert1View(store: store).transition(.opacity)
                case .missionDone: DoneView(store: store).transition(.opacity)
                default: MissionView(store: store).transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: store.phase)
            .overlay { AirPodsWarning(store: store) }
            .preferredColorScheme(.dark)
        }
        .overlay {
            if showIntro {
                DailyPodIntroView {
                    UserDefaults.standard.set(true, forKey: "dp.didShowIntro")
                    withAnimation(.easeInOut(duration: 0.3)) { showIntro = false }
                }
                .transition(.opacity)
            }
        }
        .task(id: showIntro) {
            guard !showIntro else { return }
            let key = "dp.didRequestInitialPermissions"
            guard !UserDefaults.standard.bool(forKey: key) else { return }
            UserDefaults.standard.set(true, forKey: key)
            await store.requestInitialPermissions()
        }
    }

    @ViewBuilder
    private var monitoringTab: some View {
        Group {
            switch store.phase {
            case .idle: StartView(store: store).transition(.opacity)
            case .extraDetection: ExtraView(store: store).transition(.opacity)
            default: MonitorView(store: store).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: store.phase)
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            DPBackground()
            content()
        }
    }
}

#Preview("Root") { DailyPodRootView() }

/// AirPods가 빠지거나 연결이 끊기면 화면 가운데에 크게 띄우는 경고
private struct AirPodsWarning: View {
    let store: DailyPodStore

    var body: some View {
        if store.airPodsDisconnected && store.phase != .idle {
            // 1차 알림에서는 X 버튼이 가려지지 않게 화면을 덮지 않고 위쪽에 띄운다
            let atTop = store.phase == .alert1 || store.phase == .napping
            ZStack(alignment: atTop ? .top : .center) {
                if !atTop { Color.black.opacity(0.75).ignoresSafeArea() }
                VStack(spacing: DP.Space.l) {
                    if !atTop {
                        Image(systemName: "airpodspro")
                            .font(.system(size: 72))
                    }
                    Text(store.phase == .napping ? "AirPods가 없어도 시간이 되면 알람이 울려요" : "AirPods를 착용해 주세요")
                        .font(atTop ? .headline : .title.bold())
                        .multilineTextAlignment(.center)
                    if !atTop {
                        Text("AirPods가 빠졌거나 연결이 끊겨서\n지금은 졸음을 감지하지 못해요")
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .padding(atTop ? DP.Space.m : DP.Space.xl)
                .frame(maxWidth: .infinity)
                .background(DP.danger, in: RoundedRectangle(cornerRadius: DP.radius, style: .continuous))
                .padding(.horizontal, DP.sideMargin)
            }
            .frame(maxHeight: .infinity, alignment: atTop ? .top : .center)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}
