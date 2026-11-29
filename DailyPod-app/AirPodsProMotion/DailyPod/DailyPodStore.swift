//
//  DailyPodStore.swift
//  AirPodsProMotion
//
//  DailyPod 규칙 상수, 상태 머신, 권한.
//  센서 감지(꾸벅임·정면 보정·DTW)는 아직 연결하지 않았고, 화면은 이 상태 값에 바인딩된다.
//

import SwiftUI
import UserNotifications
import Observation
import CoreMotion
import CoreLocation
import AlarmKit

// MARK: - 규칙 상수 (기준 변경은 여기서만)

enum DailyPodRules {
    /// 졸음 판정: 최근 `nodWindow` 안에 꾸벅임 `nodLimit`회 (중간발표·기존 데모 기준)
    static let nodWindow: TimeInterval = 2 * 60
    static let nodLimit = 4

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
    static let stillLimitSeconds: TimeInterval = fast ? 30 : 10 * 60
    #else
    static let stillLimitSeconds: TimeInterval = 10 * 60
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

    static var nodWindowText: String { "\(Int(nodWindow / 60))분" }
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

@MainActor
@Observable
final class DailyPodStore {
    let permissions = PermissionCenter()

    var phase: DailyPodPhase = .idle
    var selectedTab = 0
    var now = Date()

    var napMinutes = DailyPodRules.napDefault

    // 모니터링
    private(set) var calibrationEnd = Date()
    private(set) var monitoringStart = Date()
    private(set) var nodTimes: [Date] = []

    // 쪽잠
    private(set) var napEnd = Date()

    // 1차 알림
    private(set) var alert1End = Date()
    private(set) var gapEnd = Date()

    // 추가 탐지
    private(set) var extraEnd = Date()
    private(set) var stillSeconds: TimeInterval = 0

    // 미션
    private(set) var missionStepIndex = 0
    private(set) var missionStepProgress: TimeInterval = 0
    private(set) var missionRoll: Double = 0

    // 센서
    let airPods = AirPodsInterface()
    @ObservationIgnored private let alarm = AlarmService()
    /// 모니터링 중 AirPods 연결이 끊긴 상태
    private(set) var airPodsDisconnected = false
    @ObservationIgnored private var lastSampleAt = Date.distantPast
    @ObservationIgnored private var napAlarmScheduled = false
    /// 알람은 울렸지만 아직 소리가 시작되지 않은 짧은 준비 구간. 소리가 시작될 때부터 1차 알림 10초를 센다
    @ObservationIgnored private var alertPending = false
    @ObservationIgnored private var baselinePitch = 0.0
    @ObservationIgnored private var baselineRoll = 0.0
    @ObservationIgnored private var calibrationSamples: [(pitch: Double, roll: Double)] = []
    @ObservationIgnored private var excursionStart: [Date?] = [nil, nil, nil, nil]
    @ObservationIgnored private var excursionPeak = [0.0, 0.0, 0.0, 0.0]
    @ObservationIgnored private var nodArmed = [false, false, false, false]   // 방향별로 기준보다 충분히 기울어진 상태인지 (앞, 뒤, 오른쪽, 왼쪽)
    @ObservationIgnored private var lastPitch: Double?
    @ObservationIgnored private var missionLastSample: Date?

    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private var keepAlive: CLLocationManager?

    init() {
        alarm.onDismissed = { [weak self] in self?.systemAlarmDismissed() }
        alarm.onAlertBegan = { [weak self] in self?.alertSoundBegan() }
        #if DEBUG
        // 화면 확인용: `-dp-mission` 실행 인자를 주면 스트레칭 미션 화면을 바로 띄운다 (앱 UI에는 노출 안 됨)
        if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-dp-screen"),
           i + 1 < ProcessInfo.processInfo.arguments.count {
            monitoringStart = Date().addingTimeInterval(-754)
            calibrationEnd = monitoringStart
            switch ProcessInfo.processInfo.arguments[i + 1] {
            case "monitor": phase = .monitoring; nodTimes = [Date(), Date()]
            case "extra": phase = .extraDetection; extraEnd = Date().addingTimeInterval(640); stillSeconds = 215; nodTimes = [Date()]
            case "alert": phase = .alert1; alert1End = Date().addingTimeInterval(7)
            case "gap": phase = .gap; gapEnd = Date().addingTimeInterval(2)
            case "nap": phase = .napping; napMinutes = 20; napEnd = Date().addingTimeInterval(14 * 60 + 12)
            case "done": phase = .missionDone
            default: break
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-dp-mission") {
            monitoringStart = Date()
            missionStepIndex = 0
            missionStepProgress = 1.2
            missionRoll = 14
            phase = .mission
        }
        #endif
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.tick()
            }
        }
    }

    // MARK: 파생 값

    var nodCount: Int {
        nodTimes.filter { now.timeIntervalSince($0) < DailyPodRules.nodWindow }.count
    }

    /// 모니터링 시작 직후 3초 동안 정면 기준을 자동으로 잡는 중인지
    var isCalibrating: Bool { phase == .monitoring && now < calibrationEnd }
    var calibrationSecondsLeft: Int { Int(max(0, calibrationEnd.timeIntervalSince(now)).rounded(.up)) }

    var monitoringElapsed: TimeInterval { now.timeIntervalSince(monitoringStart) }
    var napRemaining: TimeInterval { max(0, napEnd.timeIntervalSince(now)) }
    var alert1Remaining: TimeInterval { max(0, alert1End.timeIntervalSince(now)) }
    var gapRemaining: TimeInterval { max(0, gapEnd.timeIntervalSince(now)) }
    var extraRemaining: TimeInterval { max(0, extraEnd.timeIntervalSince(now)) }

    var backgroundKeepAlive: Bool { keepAlive != nil && permissions.location == .granted }

    var missionTargetRoll: Double {
        missionStepIndex < DailyPodRules.missionSteps.count ? DailyPodRules.missionSteps[missionStepIndex].targetRoll : 0
    }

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
    }

    func beginSession() async {
        // 아직 답하지 않은 권한만 다시 묻고, 하나라도 허용되지 않으면 시작하지 않는다
        permissions.refresh()
        await permissions.requestAlarm()
        permissions.requestLocation()
        for _ in 0..<120 where permissions.location == .notDetermined {
            try? await Task.sleep(for: .milliseconds(500))
            permissions.refresh()
        }
        if permissions.airPodsAvailable { await permissions.requestMotion() }
        permissions.refresh()
        guard permissions.requiredGranted else { return }
        startMonitoring()
    }

    func startMonitoring() {
        monitoringStart = Date()
        calibrationEnd = monitoringStart.addingTimeInterval(DailyPodRules.calibrationSeconds)
        nodTimes = []
        stillSeconds = 0
        calibrationSamples = []
        nodArmed = [false, false, false, false]
        lastPitch = nil
        phase = .monitoring
        startKeepAlive()
        airPodsDisconnected = false
        lastSampleAt = Date()   // 시작 직후 몇 초는 센서가 들어오길 기다려 준다
        airPods.onConnectionChange = { [weak self] connected in self?.airPodsConnectionChanged(connected) }
        airPods.start { [weak self] data in self?.handleSensor(data) }
        alarm.startStandby()
    }

    func stopMonitoring() {
        airPodsDisconnected = false
        airPods.onConnectionChange = nil
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["dp.airpods"])
        nodTimes = []
        phase = .idle
        alertPending = false
        napAlarmScheduled = false
        alarm.stop()
        alarm.stopStandby()
        airPods.stop()
        stopKeepAlive()
    }

    // MARK: AirPods 연결 끊김

    /// 시뮬레이터 화면 확인용 실행 인자(`-dp-screen`)가 있으면 센서 끊김 경고를 끈다
    private static var previewMode: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-dp-screen")
        #else
        false
        #endif
    }

    private func airPodsConnectionChanged(_ connected: Bool) {
        guard phase != .idle else { return }
        if !connected {
            guard !airPodsDisconnected else { return }
            airPodsDisconnected = true
            let content = UNMutableNotificationContent()
            content.title = "AirPods 신호가 끊겼어요"
            content.body = "AirPods가 빠졌거나 연결이 끊긴 것 같아요. 끊긴 동안은 졸음을 감지하지 못해요."
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: "dp.airpods", content: content, trigger: nil))
        } else if airPodsDisconnected {
            airPodsDisconnected = false
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["dp.airpods"])
            // 다시 연결되면 정자세 기준을 새로 잡고 이어서 감지한다
            calibrationEnd = Date().addingTimeInterval(DailyPodRules.calibrationSeconds)
            calibrationSamples = []
            nodArmed = [false, false, false, false]
            lastPitch = nil
        }
    }

    // MARK: 센서 값 처리 (MonitoringController의 deliverSensorData / detectNod)

    private func handleSensor(_ d: SensorData) {
        lastSampleAt = Date()
        if airPodsDisconnected { airPodsConnectionChanged(true) }
        switch phase {
        case .monitoring:
            if isCalibrating {
                calibrationSamples.append((d.pitch, d.roll))
                baselinePitch = calibrationSamples.map(\.pitch).reduce(0, +) / Double(calibrationSamples.count)
                baselineRoll = calibrationSamples.map(\.roll).reduce(0, +) / Double(calibrationSamples.count)
                return
            }
            detectNod(d)
        case .extraDetection:
            detectNod(d)
            detectMovement(d)
        case .mission:
            judgeMission(d)
        default:
            break   // 쪽잠·알림·안내 중에는 감지를 멈춘다
        }
    }

    /// 정면 기준보다 `nodDegrees` 이상 기울었다가 `nodReturnDegrees` 안으로 돌아오면 1회.
    /// 앞으로 숙이는 것뿐 아니라 뒤로 젖히거나 좌우로 떨어지는 것도 같은 방식으로 센다
    private func detectNod(_ d: SensorData) {
        let forward = (d.pitch - baselinePitch) * DailyPodRules.nodPitchSign
        let roll = d.roll - baselineRoll
        let tilts = [forward, -forward, roll, -roll]   // 앞, 뒤, 오른쪽, 왼쪽
        #if DEBUG
        logExcursions(tilts, d.timestamp)
        #endif
        for i in tilts.indices {
            if tilts[i] >= DailyPodRules.nodDegrees {
                nodArmed[i] = true
            } else if nodArmed[i] && tilts[i] <= DailyPodRules.nodReturnDegrees {
                nodArmed = [false, false, false, false]
                registerNod()
                return
            }
        }
    }

    #if DEBUG
    private static let directionNames = ["앞", "뒤", "오른쪽", "왼쪽"]

    /// 튜닝용: 기준에서 8도 넘게 벗어났다 돌아온 움직임마다 방향, 최대 각도, 유지 시간을 콘솔에 남긴다
    private func logExcursions(_ tilts: [Double], _ time: Date) {
        for i in tilts.indices {
            if tilts[i] >= DailyPodRules.nodReturnDegrees {
                if excursionStart[i] == nil { excursionStart[i] = time; excursionPeak[i] = 0 }
                excursionPeak[i] = max(excursionPeak[i], tilts[i])
            } else if let start = excursionStart[i] {
                let counted = excursionPeak[i] >= DailyPodRules.nodDegrees
                print(String(format: "[TUNE] %@ 최대 %.0f° 유지 %.1fs %@",
                             Self.directionNames[i], excursionPeak[i], time.timeIntervalSince(start),
                             counted ? "→ 꾸벅임 집계" : "(기준 미달)"))
                excursionStart[i] = nil
            }
        }
    }
    #endif

    private func detectMovement(_ d: SensorData) {
        let turned = lastPitch.map { abs(d.pitch - $0) } ?? 0
        lastPitch = d.pitch
        if d.acceleration >= DailyPodRules.movementAcceleration || turned >= DailyPodRules.movementDegrees {
            registerMovement()
        }
    }

    /// 목표 roll 근처에서 자세를 유지한 시간만큼 단계 진행도를 올린다. 벗어나면 그 단계는 처음부터
    private func judgeMission(_ d: SensorData) {
        guard missionStepIndex < DailyPodRules.missionSteps.count else { return }
        let roll = (d.roll - baselineRoll) * DailyPodRules.missionRollSign
        let step = DailyPodRules.missionSteps[missionStepIndex]
        let ok = abs(roll - step.targetRoll) <= DailyPodRules.missionToleranceDegrees
        let dt = max(0, min(0.2, d.timestamp.timeIntervalSince(missionLastSample ?? d.timestamp)))
        missionLastSample = d.timestamp
        updateMission(roll: roll, stepProgress: ok ? missionStepProgress + dt : 0)
    }

    /// 잠금·홈 화면에서 시스템 알람을 끈 경우 = 앱의 X 버튼과 같다
    private func systemAlarmDismissed() {
        if alertPending || phase == .napping { alertSoundBegan() }
        dismissAlert1()
    }

    /// 알림음이 실제로 시작된 순간 1차 알림 화면과 10초 카운트다운을 시작한다
    private func alertSoundBegan() {
        guard phase == .monitoring || phase == .extraDetection || phase == .napping else { return }
        alertPending = false
        napAlarmScheduled = false
        alert1End = Date().addingTimeInterval(DailyPodRules.alert1Seconds)
        phase = .alert1
    }

    // MARK: 꾸벅임 / 미동

    /// 센서 감지 로직이 꾸벅임 1회를 확정할 때 호출
    func registerNod() {
        guard !alertPending, phase == .monitoring || phase == .extraDetection else { return }
        nodTimes.append(Date())
        pruneNods()
        if nodCount >= DailyPodRules.nodLimit {
            phase == .extraDetection ? startMission() : startAlert1()
        }
    }

    /// 센서 감지 로직이 움직임을 확인할 때 호출 (추가 탐지의 미동 시간 초기화)
    func registerMovement() { stillSeconds = 0 }

    private func pruneNods() {
        nodTimes.removeAll { now.timeIntervalSince($0) >= DailyPodRules.nodWindow }
    }

    // MARK: 쪽잠

    func startNap() {
        guard phase == .monitoring else { return }
        nodTimes = []
        napEnd = Date().addingTimeInterval(TimeInterval(napMinutes * 60))
        alarm.canPlayInBackground = permissions.location == .granted
        alarm.ring(after: TimeInterval(napMinutes * 60))
        napAlarmScheduled = alarm.isAuthorized
        phase = .napping
    }

    func cancelNap() {
        guard phase == .napping else { return }
        alarm.stop()
        alertPending = false
        napAlarmScheduled = false
        phase = .monitoring
    }

    // MARK: 1차 알림 → 추가 탐지 / 미션

    /// 알람을 울리고, 알림음이 시작되면 `alertSoundBegan`이 1차 알림 단계로 넘긴다
    func startAlert1() {
        guard !alertPending else { return }
        alertPending = true
        alarm.ringNow()
    }

    /// X 버튼 또는 시스템 알람 끄기
    func dismissAlert1() {
        guard phase == .alert1 else { return }
        alarm.stop()
        nodTimes = []
        stillSeconds = 0
        extraEnd = Date().addingTimeInterval(DailyPodRules.extraDetectionSeconds)
        phase = .extraDetection
    }

    func startMission() {
        alarm.stop()
        alarm.playMissionMusic()
        missionStepIndex = 0
        missionStepProgress = 0
        missionRoll = 0
        missionLastSample = nil
        phase = .mission
    }

    /// 센서 판정 로직이 단계 진행도를 갱신할 때 호출
    func updateMission(roll: Double, stepProgress: TimeInterval) {
        missionRoll = roll
        missionStepProgress = stepProgress
        if stepProgress >= DailyPodRules.missionSteps[missionStepIndex].seconds {
            advanceMissionStep()
        }
    }

    private func advanceMissionStep() {
        missionStepProgress = 0
        missionStepIndex += 1
        if missionStepIndex >= DailyPodRules.missionSteps.count {
            alarm.stop()   // 미션이 끝나면 음악도 바로 멈춘다
            phase = .missionDone
        }
    }

    func finishMission() {
        nodTimes = []
        stillSeconds = 0
        monitoringStart = Date()
        phase = .monitoring
    }

    // MARK: 시간 진행

    private func tick() {
        let previous = now
        now = Date()
        let dt = now.timeIntervalSince(previous)
        // AirPods를 귀에서 빼면 연결 끊김 신호가 안 오고 센서 값만 끊긴다
        if phase != .idle, !airPodsDisconnected, !Self.previewMode, now.timeIntervalSince(lastSampleAt) > 2 {
            airPodsConnectionChanged(false)
        }

        switch phase {
        case .monitoring:
            pruneNods()
        case .napping:
            if now >= napEnd {
                if !napAlarmScheduled {
                    startAlert1()                       // 예약된 알람이 없으면 지금 울린다
                } else if now >= napEnd.addingTimeInterval(6) {
                    alertSoundBegan()                   // 알람 신호가 오지 않으면 화면이라도 넘긴다
                }
            }
        case .alert1:
            if now >= alert1End {
                alarm.stop()   // 1차 알림 10초가 끝나면 알림음도 멈춘다
                gapEnd = now.addingTimeInterval(DailyPodRules.gapSeconds)
                phase = .gap
            }
        case .gap:
            if now >= gapEnd { startMission() }
        case .extraDetection:
            pruneNods()
            stillSeconds += dt
            if stillSeconds >= DailyPodRules.stillLimitSeconds {
                startMission()
            } else if now >= extraEnd {
                nodTimes = []
                stillSeconds = 0
                phase = .monitoring
            }
        default:
            break
        }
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
