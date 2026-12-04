//
//  DailyPodIntro.swift
//  AirPodsProMotion
//
//  첫 실행 때 한 번만 보여 주는 소개 화면 3장. 숫자는 `DailyPodRules`에서 가져와 규칙을 바꿔도 어긋나지 않는다.
//

import SwiftUI

struct DailyPodIntroView: View {
    var onFinish: () -> Void

    @State private var page = 0
    private let lastPage = 2

    var body: some View {
        ZStack {
            DPBackground()
            VStack(alignment: .leading, spacing: 0) {
                TabView(selection: $page) {
                    IntroPage(step: "01", title: "꾸벅임을 세요",
                              text: "AirPods가 고개의 움직임을 읽어요. \(DailyPodRules.nodWindowText) 안에 \(DailyPodRules.nodLimit)번 꾸벅이면 졸음으로 판단해요.") {
                        ZStack {
                            SegmentedRing(count: DailyPodRules.nodLimit - 1, total: DailyPodRules.nodLimit, color: DP.warning, lineWidth: 6)
                            Text("\(DailyPodRules.nodLimit - 1) / \(DailyPodRules.nodLimit)")
                                .font(.dpMono(44, weight: .light)).foregroundStyle(DP.warning)
                        }
                        .frame(width: 180, height: 180)
                    }
                    .tag(0)

                    IntroPage(step: "02", title: "알림으로 깨워요",
                              text: "알림이 울리면 X를 눌러 끌 수 있어요. 끄면 \(Int(DailyPodRules.extraDetectionSeconds / 60))분 동안 더 지켜봐요.") {
                        ProgressRing(progress: 0.6, lineWidth: 4, track: DP.surfaceRaised, color: .white,
                                     accessibilityLabel: "") {
                            Image(systemName: "xmark").font(.system(size: 36, weight: .semibold))
                                .foregroundStyle(DP.alertRed)
                                .frame(width: 112, height: 112)
                                .background(.white, in: Circle())
                        }
                        .frame(width: 140, height: 140)
                    }
                    .tag(1)

                    IntroPage(step: "03", title: "스트레칭으로 깨요",
                              text: "다시 졸면 스트레칭 미션이 시작돼요. 쪽잠이 필요하면 쪽잠 탭에서 시간을 정하세요.") {
                        VStack(spacing: DP.Space.s) {
                            Text("스트레칭 미션").font(.subheadline.weight(.semibold)).foregroundStyle(DP.missionAccent)
                            Text("오른쪽으로 기울이기").font(.title2.bold()).foregroundStyle(DP.missionText)
                            ProgressBar(progress: 0.4, height: 4, track: Color.white.opacity(0.12), color: DP.missionAccent)
                                .padding(.top, DP.Space.s)
                        }
                        .padding(DP.Space.xl)
                        .frame(maxWidth: .infinity)
                        .background(DP.missionBg, in: RoundedRectangle(cornerRadius: DP.radius, style: .continuous))
                    }
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: DP.Space.s) {
                    ForEach(0...lastPage, id: \.self) { i in
                        Capsule().fill(i == page ? Color.white : DP.surfaceRaised)
                            .frame(width: i == page ? 24 : 8, height: 4)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: page)
                .padding(.bottom, DP.Space.xl)
                .accessibilityHidden(true)

                Button(page == lastPage ? "시작하기" : "다음") {
                    if page == lastPage { onFinish() } else { withAnimation { page += 1 } }
                }
                .buttonStyle(PrimaryButtonStyle())

                Button("건너뛰기") { onFinish() }
                    .font(.subheadline).foregroundStyle(DP.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .opacity(page == lastPage ? 0 : 1)
                    .disabled(page == lastPage)
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
        }
    }
}

private struct IntroPage<Illustration: View>: View {
    let step: String
    let title: String
    let text: String
    @ViewBuilder var illustration: () -> Illustration

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            illustration()
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Spacer(minLength: DP.Space.xxl)
            Text(step).font(.subheadline.monospacedDigit()).foregroundStyle(DP.textSecondary)
            Text(title).font(.largeTitle.bold()).foregroundStyle(DP.textPrimary)
                .padding(.top, DP.Space.s)
            Text(text).font(.body).foregroundStyle(DP.textSecondary)
                .padding(.top, DP.Space.m)
            Spacer(minLength: DP.Space.xl)
        }
    }
}

#Preview("Intro") { DailyPodIntroView(onFinish: {}) }
