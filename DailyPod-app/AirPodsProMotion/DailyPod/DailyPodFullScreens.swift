//
//  DailyPodFullScreens.swift
//  AirPodsProMotion
//
//  전체 화면: 1차 알림(Alert1) / 스트레칭 미션(Mission) / 미션 완료(Done).
//

import SwiftUI
import SceneKit

// MARK: - 쪽잠 카운트다운

struct NapCountdownView: View {
    @Bindable var store: DailyPodStore

    var body: some View {
        ZStack {
            DPBackground()
            VStack(spacing: 0) {
                Spacer()
                VStack(spacing: 12) {
                    Text("쪽잠 중").font(.body.weight(.medium)).foregroundStyle(DP.textSecondary)
                    Text(formatClock(store.napRemaining)).font(.dpMono(88, weight: .light)).foregroundStyle(DP.textPrimary)
                        .minimumScaleFactor(0.5).lineLimit(1)
                    Text("\(store.napEnd.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Locale(identifier: "ko_KR"))))에 알람이 울려요")
                        .font(.body).foregroundStyle(DP.textSecondary)
                }
                ProgressBar(progress: 1 - store.napRemaining / TimeInterval(max(1, store.napMinutes * 60)), height: 3)
                    .padding(.top, DP.Space.xxl).padding(.horizontal, DP.Space.xl)
                Spacer()
                Button("쪽잠 취소") { store.cancelNap() }.buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
        }
    }
}

// MARK: - 1차 알림 (Alert1 + 3초 대기)

struct Alert1View: View {
    @Bindable var store: DailyPodStore

    var body: some View {
        let waiting = store.phase == .gap
        ZStack {
            DPBackground(style: waiting ? .gap : .alert)
            VStack(spacing: 0) {
                Spacer()
                if waiting {
                    Text("\(Int(store.gapRemaining.rounded(.up)))초 뒤")
                        .font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                    Text("스트레칭 미션이\n시작돼요")
                        .font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).padding(.top, DP.Space.s)
                    if store.isCalibrating {
                        // 쪽잠 뒤: 이 3초 동안 정면 보정을 한다
                        Text("정면을 바라봐 주세요")
                            .font(.title2.bold()).foregroundStyle(.white).padding(.top, DP.Space.xxl)
                        Text("곧 고개를 오른쪽, 왼쪽으로 차례로 기울여요.")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8)).padding(.top, DP.Space.s)
                    }
                } else {
                    Text("졸고 있어요")
                        .font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                    Text("\(Int(store.alert1Remaining.rounded(.up)))")
                        .font(.dpMono(120, weight: .light)).foregroundStyle(.white)
                        .padding(.top, DP.Space.s)
                    ProgressRing(progress: store.alert1Remaining / DailyPodRules.alert1Seconds,
                                 lineWidth: 4, track: .white.opacity(0.25), color: .white,
                                 accessibilityLabel: "자동 종료까지 남은 시간") {
                        Button { store.dismissAlert1() } label: {
                            Image(systemName: "xmark").font(.system(size: 44, weight: .semibold))
                                .foregroundStyle(DP.alertRed)
                                .frame(width: 128, height: 128)
                                .background(.white, in: Circle())
                        }
                        .accessibilityLabel("알림 끄기")
                    }
                    .frame(width: 148, height: 148)
                    .padding(.top, DP.Space.xxl)
                    Text("누르면 \(Int(DailyPodRules.extraDetectionSeconds / 60))분 동안 더 지켜봐요.\n누르지 않으면 스트레칭 미션이 시작돼요.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                        .padding(.top, DP.Space.xl)
                }
                Spacer()
            }
            .padding(.horizontal, DP.sideMargin)
        }
    }
}

// MARK: - 스트레칭 미션 (Mission)

struct MissionView: View {
    @Bindable var store: DailyPodStore

    private var steps: [DailyPodRules.MissionStep] { DailyPodRules.missionSteps }

    private var progress: Double {
        let total = steps.reduce(0) { $0 + $1.seconds }
        let done = steps.prefix(store.missionStepIndex).reduce(0) { $0 + $1.seconds }
        return (done + store.missionStepProgress) / total
    }

    var body: some View {
        ZStack {
            DPBackground(style: .mission)
            VStack(spacing: DP.Space.xl) {
                VStack(spacing: DP.Space.s) {
                    Text("스트레칭 미션").font(.subheadline.weight(.semibold)).foregroundStyle(DP.missionAccent)
                    Text(store.isCalibrating ? "정면을 바라봐 주세요 · \(store.calibrationSecondsLeft)초"
                         : (store.missionStepIndex < steps.count ? steps[store.missionStepIndex].text : ""))
                        .font(.system(size: 32, weight: .bold)).foregroundStyle(DP.missionText)
                        .multilineTextAlignment(.center)
                }

                HeadGuideView(roll: store.missionRoll, targetRoll: store.missionTargetRoll)
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("머리 기울기 가이드")

                HStack(spacing: DP.Space.xl) {
                    legend(Color(HeadGuideView.userSkin), solid: true, "내 머리")
                    legend(Color(HeadGuideView.targetSkin), solid: false, "목표 자세")
                }

                VStack(spacing: DP.Space.m) {
                    Text(store.isCalibrating ? "똑바로 앉아 정면을 보면\n미션이 처음부터 다시 시작돼요."
                         : "주황색 머리 모양에 맞춰 고개를 기울여 보세요.\n동작을 마치면 소리가 멈춰요.")
                        .font(.footnote).foregroundStyle(DP.missionMuted).multilineTextAlignment(.center)
                    ProgressBar(progress: progress, height: 4, track: Color.white.opacity(0.12), color: DP.missionAccent)
                }
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xxl)
        }
    }

    private func legend(_ color: Color, solid: Bool, _ title: String) -> some View {
        HStack(spacing: DP.Space.s) {
            Circle().fill(color.opacity(solid ? 1 : 0.5)).frame(width: 12, height: 12)
            Text(title).font(.footnote).foregroundStyle(DP.missionMuted)
        }
    }
}

/// 기술 검증 앱의 `StretchGuideViewController`와 같은 장면: 내 머리(청록, 불투명)와 목표 자세(주황, 반투명)를
/// 목 위 피벗에서 겹쳐 보여 준다. 각도는 도(degree) 단위로 받고, 센서 연결 시 pitch/yaw도 같은 방식으로 넣는다.
struct HeadGuideView: UIViewRepresentable {
    var roll: Double
    var targetRoll: Double
    var pitch: Double = 0
    var yaw: Double = 0

    static let userSkin = UIColor(white: 0.86, alpha: 1)
    static let targetSkin = UIColor(red: 0.91, green: 0.69, blue: 0.38, alpha: 1)

    final class Coordinator {
        let user = HeadGuideView.makeFigure(skin: HeadGuideView.userSkin, feature: UIColor(white: 0.12, alpha: 1), opacity: 1)
        let target = HeadGuideView.makeFigure(skin: HeadGuideView.targetSkin,
                                              feature: UIColor(red: 0.40, green: 0.28, blue: 0.12, alpha: 1), opacity: 0.4)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false

        let scene = SCNScene()
        view.scene = scene

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, -0.8, 8.5)
        scene.rootNode.addChildNode(camera)

        let omni = SCNNode()
        omni.light = SCNLight()
        omni.light?.type = .omni
        omni.position = SCNVector3(0, 8, 10)
        scene.rootNode.addChildNode(omni)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor.darkGray
        scene.rootNode.addChildNode(ambient)

        context.coordinator.target.scale = SCNVector3(1.06, 1.06, 1.06)   // 내 머리와 겹쳐도 깜빡이지 않게 약간 크게
        scene.rootNode.addChildNode(Self.makeBody())
        scene.rootNode.addChildNode(context.coordinator.user)
        scene.rootNode.addChildNode(context.coordinator.target)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        let rad = Float.pi / 180
        context.coordinator.user.eulerAngles = SCNVector3(Float(-pitch) * rad, Float(-yaw) * rad, Float(-roll) * rad)
        context.coordinator.target.eulerAngles = SCNVector3(0, 0, Float(-targetRoll) * rad)
    }

    /// 정면에서 본 얼굴(눈·코·입·귀)을 목 위 피벗에 올린 모양이라 기울이면 머리가 휘어 돌아간다.
    static func makeFigure(skin: UIColor, feature: UIColor, opacity: CGFloat) -> SCNNode {
        func material(_ c: UIColor) -> SCNMaterial {
            let m = SCNMaterial()
            m.diffuse.contents = c
            m.lightingModel = .blinn
            m.transparency = opacity
            return m
        }
        func part(_ g: SCNGeometry, _ c: UIColor, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
            g.firstMaterial = material(c)
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, y, z)
            return n
        }
        let pivot = SCNNode()
        pivot.position = SCNVector3(0, -1.4, 0)
        let head = SCNNode()
        head.position = SCNVector3(0, 1.5, 0)
        pivot.addChildNode(head)

        let skull = part(SCNSphere(radius: 1.2), skin, 0, 0, 0)
        skull.scale = SCNVector3(0.92, 1.15, 0.95)
        head.addChildNode(skull)
        head.addChildNode(part(SCNSphere(radius: 0.12), feature, -0.42, 0.25, 1.03))
        head.addChildNode(part(SCNSphere(radius: 0.12), feature, 0.42, 0.25, 1.03))
        let nose = part(SCNCone(topRadius: 0, bottomRadius: 0.16, height: 0.35), skin, 0, -0.1, 1.25)
        nose.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        head.addChildNode(nose)
        head.addChildNode(part(SCNBox(width: 0.7, height: 0.08, length: 0.06, chamferRadius: 0.03), feature, 0, -0.55, 1.03))
        let leftEar = part(SCNSphere(radius: 0.22), skin, -1.1, 0, 0); leftEar.scale = SCNVector3(0.5, 1, 0.8)
        let rightEar = part(SCNSphere(radius: 0.22), skin, 1.1, 0, 0); rightEar.scale = SCNVector3(0.5, 1, 0.8)
        head.addChildNode(leftEar)
        head.addChildNode(rightEar)

        if opacity < 1 { pivot.enumerateHierarchy { n, _ in n.renderingOrder = 10 } }
        return pivot
    }

    /// 목과 어깨: 고정된 기준이라 머리의 기울기를 읽기 쉽다.
    static func makeBody() -> SCNNode {
        let body = SCNNode()
        let gray = UIColor(white: 0.30, alpha: 1)
        let neck = SCNNode(geometry: SCNCylinder(radius: 0.42, height: 1.2))
        neck.geometry?.firstMaterial?.diffuse.contents = gray
        neck.position = SCNVector3(0, -1.9, 0)
        let shoulders = SCNNode(geometry: SCNBox(width: 4.4, height: 0.7, length: 1.4, chamferRadius: 0.3))
        shoulders.geometry?.firstMaterial?.diffuse.contents = gray
        shoulders.position = SCNVector3(0, -2.8, 0)
        body.addChildNode(neck)
        body.addChildNode(shoulders)
        return body
    }
}

// MARK: - 미션 완료 (Done)

struct DoneView: View {
    @Bindable var store: DailyPodStore

    var body: some View {
        ZStack {
            DPBackground(style: .success)
            VStack(spacing: 0) {
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72)).foregroundStyle(DP.success)
                    .accessibilityHidden(true)
                Text("잠이 깼어요").font(.largeTitle.bold()).foregroundStyle(DP.textPrimary)
                    .padding(.top, DP.Space.l)
                Text("꾸벅임 기록과 움직임 없음 시간을 0으로 돌려놨어요.")
                    .font(.subheadline).foregroundStyle(DP.textSecondary).padding(.top, DP.Space.s)
                Spacer()
                Text("2초 뒤 자동으로 돌아가요")
                    .font(.footnote).foregroundStyle(DP.textSecondary).padding(.bottom, DP.Space.m)
                Button("공부 이어가기") { store.finishMission() }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, DP.sideMargin)
            .padding(.vertical, DP.Space.xl)
        }
    }
}
