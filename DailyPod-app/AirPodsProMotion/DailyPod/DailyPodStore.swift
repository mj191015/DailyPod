//
//  DailyPodStore.swift
//  AirPodsProMotion
//
//  DailyPod 규칙 상수, 권한, 그리고 화면과 시스템을 잇는 스토어.
//  상태 전환 규칙은 `DailyPodSession`에 있다.
//

import SwiftUI
import UserNotifications
import Observation
import CoreMotion
import CoreLocation
import AlarmKit
import AudioToolbox

// MARK: - 규칙 상수 (기준 변경은 여기서만)

enum DailyPodRules {
    /// 졸음 판정: 최근 `nodWindow` 안에 꾸벅임 `nodLimit`회 (중간발표·기존 데모 기준)
    /// 사용자가 설정 탭에서 바꿀 수 있다 (`DPSettings`)
    static var nodWindow: TimeInterval { TimeInterval(DPSettings.nodWindowSeconds) }
    static var nodLimit: Int { DPSettings.nodLimit }

    static let calibrationSeconds: TimeInterval = 3
    static let alert1Seconds: TimeInterval = 10
    static let gapSeconds: TimeInterval = 3
    #if DEBUG
    static let extraDetectionSeconds: TimeInterval = ProcessInfo.processInfo.arguments.contains("-dp-fast") ? 60 : 15 * 60
    #else
    static let extraDetectionSeconds: TimeInterval = 15 * 60
    #endif
    #if DEBUG
    /// 테스트용: `-dp-fast` 실행 인자를 주면 추가 탐지를 1분, 미동 판정을 30초로 줄인다
    static let fast = ProcessInfo.processInfo.arguments.contains("-dp-fast")
    static var stillLimitSeconds: TimeInterval { fast ? 30 : TimeInterval(DPSettings.stillSeconds) }
    #else
    /// 사용자가 설정 탭에서 바꿀 수 있다 (`DPSettings`)
    static var stillLimitSeconds: TimeInterval { TimeInterval(DPSettings.stillSeconds) }
    #endif

    static let napPresets = [10, 15, 30, 60]
    static let napRange = 1...60
    static let napStep = 1
    static let napDefault = 20

    /// 꾸벅임 판정: 정면 기준보다 이 각도 이상 숙였다가 돌아오면 1회 (18°는 실측 검증 전 임시값)
    static let nodDegrees: Double = 18
    /// 숙인 뒤 이 각도 안으로 돌아오면 "돌아왔다"로 본다 (떨림으로 중복 집계되는 것을 막는 여유)
    static let nodReturnDegrees: Double = 8
    /// 숙인 방향의 pitch 부호. 실기기에서 반대로 나오면 이 값만 바꾼다 (-1 ↔ 1)
    static let nodPitchSign: Double = -1

    /// 움직임 판정: 가속도(g) 또는 자세 변화가 이 값을 넘으면 "움직였다"
    static let movementAcceleration: Double = 0.06
    static let movementDegrees: Double = 6
    /// 개발자용: 자세 변화를 몇 초 전 값과 비교할지. 실기기에서 시험할 때 이 값만 바꾼다 (예: 1).
    /// 기본 0.02초(20ms)는 직전 센서 값과 비교한다. 사용자 설정에는 노출하지 않는다
    static let movementCompareInterval: TimeInterval = 0.02

    /// 미션 판정: 목표 roll과 이 각도 이내면 자세를 유지한 것으로 본다. roll 부호가 반대면 `missionRollSign`만 바꾼다
    static let missionToleranceDegrees: Double = 10
    static let missionRollSign: Double = 1

    /// 스트레칭 미션 단계. 목표 자세와 시간은 `StretchMission.keyframes`(기술 검증 코드)를 그대로 따른다.
    struct MissionStep {
        let label: String
        let text: String
        let seconds: TimeInterval
        let targetRoll: Double   // degrees
    }
    static let missionSteps: [MissionStep] = StretchMission.keyframes.dropFirst().map { k in
        let side = k.roll > 0 ? "오른쪽" : (k.roll < 0 ? "왼쪽" : "정면")
        return MissionStep(label: "\(side) \(String(format: "%g", k.hold))초", text: k.label,
                           seconds: k.hold, targetRoll: k.roll * 180 / .pi)
    }

    static var nodWindowText: String { DPSettings.durationText(Int(nodWindow)) }
}

// MARK: - 상태

enum DailyPodPhase: Equatable {
    case idle, monitoring, napping
    case alert1, gap
    case extraDetection
    case mission, missionDone

    var isFullScreen: Bool {
        switch self {
        case .napping, .alert1, .gap, .mission, .missionDone: return true
        default: return false
        }
    }
}

// MARK: - 권한 (시스템 허용/허용 안 함 창을 그대로 사용)

enum PermissionState {
    case notDetermined, granted, denied
}

@MainActor
@Observable
final class PermissionCenter: NSObject, CLLocationManagerDelegate {
    var motion: PermissionState = .notDetermined
    var alarm: PermissionState = .notDetermined
    var location: PermissionState = .notDetermined
    /// 알림 권한 (AirPods 연결 끊김 안내용, 필수는 아님)
    var notification: PermissionState = .notDetermined

    @ObservationIgnored private let locationManager = CLLocationManager()
    @ObservationIgnored private let headphones = CMHeadphoneMotionManager()

    /// 헤드폰 모션을 쓸 수 있는지. 연결 여부는 `AirPodsInterface.isConnected`로 판단한다
    var airPodsAvailable: Bool { headphones.isDeviceMotionAvailable }

    /// 모션·알람·위치 모두 허용해야 모니터링을 시작할 수 있다
    var requiredGranted: Bool { motion == .granted && alarm == .granted && location == .granted }

    /// 허용되지 않은 권한 이름들 (안내 문구용)
    var missingNames: [String] {
        var names: [String] = []
        if motion != .granted { names.append("모션 및 피트니스") }
        if alarm != .granted { names.append("알람") }
        if location != .granted { names.append("위치") }
        return names
    }

    override init() {
        super.init()
        locationManager.delegate = self
        refresh()
    }

    func refresh() {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .authorized: motion = .granted
        case .denied, .restricted: motion = .denied
        default: motion = .notDetermined
        }
        switch AlarmManager.shared.authorizationState {
        case .authorized: alarm = .granted
        case .denied: alarm = .denied
        default: alarm = .notDetermined
        }
        switch locationManager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: location = .granted
        case .denied, .restricted: location = .denied
        default: location = .notDetermined
        }
    }

    func refreshNotification() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: notification = .granted
        case .denied: notification = .denied
        default: notification = .notDetermined
        }
    }

    func requestNotification() async {
        await refreshNotification()
        guard notification == .notDetermined else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .timeSensitive])
        await refreshNotification()
    }

    func requestMotion() async {
        guard motion == .notDetermined else { return }
        headphones.startDeviceMotionUpdates(to: .main) { _, _ in }
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(500))
            refresh()
            if motion != .notDetermined { break }
        }
        headphones.stopDeviceMotionUpdates()
    }

    func requestAlarm() async {
        guard alarm == .notDetermined else { return }
        _ = try? await AlarmManager.shared.requestAuthorization()
        refresh()
    }

    func requestLocation() {
        guard location == .notDetermined else { return }
        locationManager.requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.refresh() }
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - 스토어

/// 화면과 시스템(센서·알람·알림·타이머)을 `DailyPodSession`의 상태 전환 규칙에 연결한다
@MainActor
@Observable
final class DailyPodStore {
    let permissions = PermissionCenter()
    private let session = DailyPodSession()

    var selectedTab = 0
    var napMinutes = DailyPodRules.napDefault

    // 센서
    let airPods = AirPodsInterface()
    @ObservationIgnored private let alarm = AlarmService()

    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var vibrationTask: Task<Void, Never>?
    @ObservationIgnored private var keepAlive: CLLocationManager?

    init() {
        DPSettings.migrate()
        alarm.onDismissed = { [weak self] in
            guard let self else { return }
            perform(session.systemAlarmDismissed(at: Date()))
        }
        alarm.onAlertBegan = { [weak self] in
            guard let self else { return }
            perform(session.alarmSoundBegan(at: Date()))
        }
        #if DEBUG
        // 화면 확인용: `-dp-screen <이름>` 또는 `-dp-mission` 실행 인자 (앱 UI에는 노출 안 됨)
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-dp-screen"), i + 1 < arguments.count {
            session.ignoresSensorSilence = true
            if arguments[i + 1] == "nap" { napMinutes = 20 }
            session.loadPreview(arguments[i + 1])
        }
        if arguments.contains("-dp-mission") { session.loadPreview("mission") }
        #endif
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { continue }
                perform(session.tick(at: Date()))
            }
        }
    }

    // MARK: 화면이 읽는 값

    var phase: DailyPodPhase { session.phase }
    var canStartNap: Bool { session.canStartNap }
    var nodCount: Int { session.nodCount }
    var isCalibrating: Bool { session.isCalibrating }
    var calibrationSecondsLeft: Int { session.calibrationSecondsLeft }
    var monitoringElapsed: TimeInterval { session.monitoringElapsed }
    var napEnd: Date { session.napEnd }
    var napRemaining: TimeInterval { session.napRemaining }
    var alert1Remaining: TimeInterval { session.alert1Remaining }
    var gapRemaining: TimeInterval { session.gapRemaining }
    var extraRemaining: TimeInterval { session.extraRemaining }
    var stillSeconds: TimeInterval { session.stillSeconds }
    var missionStepIndex: Int { session.missionStepIndex }
    var missionStepProgress: TimeInterval { session.missionStepProgress }
    var missionRoll: Double { session.missionRoll }
    var missionTargetRoll: Double { session.missionTargetRoll }
    var airPodsDisconnected: Bool { session.airPodsDisconnected }

    var backgroundKeepAlive: Bool { keepAlive != nil && permissions.location == .granted }

    // MARK: 시작 / 종료

    /// 앱을 처음 실행할 때 시스템 허용 창을 차례로 띄운다 (알람 → 위치 → 모션)
    func requestInitialPermissions() async {
        await permissions.requestNotification()
        permissions.refresh()
        await permissions.requestNotification()
        await permissions.requestAlarm()
        permissions.requestLocation()
        for _ in 0..<120 where permissions.location == .notDetermined {
            try? await Task.sleep(for: .milliseconds(500))
            permissions.refresh()
        }
        await permissions.requestMotion()
        airPods.startConnectionUpdates()
    }

    func beginSession() async {
        // 아직 답하지 않은 권한만 다시 묻고, 하나라도 허용되지 않거나 AirPods가 연결돼 있지 않으면 시작하지 않는다
        permissions.refresh()
        await permissions.requestAlarm()
        permissions.requestLocation()
        for _ in 0..<120 where permissions.location == .notDetermined {
            try? await Task.sleep(for: .milliseconds(500))
            permissions.refresh()
        }
        if permissions.airPodsAvailable { await permissions.requestMotion() }
        permissions.refresh()
        airPods.startConnectionUpdates()
        guard permissions.requiredGranted else { return }
        // 모션 권한을 방금 받았다면 연결 알림이 조금 뒤에 오므로 최대 2초 기다린다
        for _ in 0..<20 where !airPods.isConnected {
            try? await Task.sleep(for: .milliseconds(100))
        }
        startMonitoring()
    }

    func startMonitoring() {
        perform(session.start(airPodsConnected: airPods.isConnected, at: Date()))
        guard session.phase == .monitoring else { return }
        startKeepAlive()
        airPods.onConnectionChange = { [weak self] connected in
            guard let self else { return }
            perform(session.connectionChanged(connected, at: Date()))
        }
        airPods.start { [weak self] data in
            guard let self else { return }
            perform(session.sensor(data, at: Date()))
        }
        alarm.startStandby()
    }

    func stopMonitoring() {
        airPods.onConnectionChange = nil
        perform(session.stop())
        alarm.stopStandby()
        airPods.stop()
        stopKeepAlive()
    }

    // MARK: 사용자 조작

    func startNap() {
        perform(session.startNap(minutes: napMinutes, alarmAuthorized: alarm.isAuthorized, at: Date()))
        // 쪽잠이 끝나거나 취소된 뒤의 "정면을 바라봐 주세요" 안내가 보이도록 모니터링 탭으로 돌려 둔다
        if session.phase == .napping { selectedTab = 0 }
    }

    func cancelNap() { perform(session.cancelNap(at: Date())) }

    /// X 버튼
    func dismissAlert1() { perform(session.dismissAlert(at: Date())) }

    func finishMission() { perform(session.finishMission(at: Date())) }

    // MARK: 세션이 요청한 일 실행

    private func perform(_ effects: [DailyPodEffect]) {
        for effect in effects {
            switch effect {
            case .ringAlarmNow: alarm.ringNow()
            case .scheduleNapAlarm(let seconds): alarm.ring(after: seconds)
            case .stopAlarm: alarm.stop()
            case .playMissionMusic: alarm.playMissionMusic()
            case .playAlertSound: alarm.playAlertSound()
            case .startVibrating: startVibrating()
            case .stopVibrating:
                vibrationTask?.cancel()
                vibrationTask = nil
            case .showDisconnectWarning: showDisconnectNotification()
            case .clearDisconnectWarning:
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["dp.airpods"])
            }
        }
    }

    /// 멈추라고 할 때까지 진동을 반복한다
    private func startVibrating() {
        vibrationTask?.cancel()
        vibrationTask = Task {
            while !Task.isCancelled {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                try? await Task.sleep(for: .milliseconds(1200))
            }
        }
    }

    private func showDisconnectNotification() {
        let content = UNMutableNotificationContent()
        content.title = "AirPods 신호가 끊겼어요"
        content.body = session.phase == .napping
            ? "AirPods가 없으면 쪽잠이 끝날 때 진동으로 깨워 드려요."
            : "AirPods가 빠졌거나 연결이 끊긴 것 같아요. 끊긴 동안은 졸음을 감지하지 못해요."
        // 폰 스피커를 쓰지 않으므로 알림 소리는 넣지 않는다
        content.interruptionLevel = .timeSensitive
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "dp.airpods", content: content, trigger: nil))
    }

    // MARK: 화면 꺼도 감지 (위치 사용)

    private func startKeepAlive() {
        guard permissions.location == .granted, keepAlive == nil else { return }
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = kCLDistanceFilterNone
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.startUpdatingLocation()
        keepAlive = manager
    }

    private func stopKeepAlive() {
        keepAlive?.stopUpdatingLocation()
        keepAlive = nil
    }
}
