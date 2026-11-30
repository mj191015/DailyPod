//
//  DailyPodRootView.swift
//  AirPodsProMotion
//
//  탭(모니터링 / 쪽잠 / 설정)과 전체 화면 알림을 묶는 루트.
//

import SwiftUI

struct DailyPodRootView: View {
    @State private var store = DailyPodStore()

    var body: some View {
        TabView(selection: $store.selectedTab) {
            Tab("모니터링", systemImage: "waveform.path.ecg", value: 0) {
                screen { monitoringTab }
            }
            Tab("쪽잠", systemImage: "moon", value: 1) {
                screen { NapView(store: store) }
            }
        }
        .overlay { AirPodsWarning(store: store) }
        .tint(.white)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: Binding(get: { store.phase.isFullScreen }, set: { _ in })) {
            Group {
                switch store.phase {
                case .napping: NapCountdownView(store: store)
                case .alert1, .gap: Alert1View(store: store)
                case .missionDone: DoneView(store: store)
                default: MissionView(store: store)
                }
            }
            .overlay { AirPodsWarning(store: store) }
            .preferredColorScheme(.dark)
        }
        .task {
            let key = "dp.didRequestInitialPermissions"
            guard !UserDefaults.standard.bool(forKey: key) else { return }
            UserDefaults.standard.set(true, forKey: key)
            await store.requestInitialPermissions()
        }
    }

    @ViewBuilder
    private var monitoringTab: some View {
        switch store.phase {
        case .idle: StartView(store: store)
        case .extraDetection: ExtraView(store: store)
        default: MonitorView(store: store)
        }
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
            ZStack {
                Color.black.opacity(0.75).ignoresSafeArea()
                VStack(spacing: DP.Space.l) {
                    Image(systemName: "airpodspro")
                        .font(.system(size: 72))
                    Text("AirPods를 착용해 주세요")
                        .font(.title.bold())
                        .multilineTextAlignment(.center)
                    Text("AirPods가 빠졌거나 연결이 끊겨서\n지금은 졸음을 감지하지 못해요")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .opacity(0.9)
                }
                .foregroundStyle(.white)
                .padding(DP.Space.xl)
                .frame(maxWidth: .infinity)
                .background(DP.danger, in: RoundedRectangle(cornerRadius: DP.radius, style: .continuous))
                .padding(.horizontal, DP.sideMargin)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}
