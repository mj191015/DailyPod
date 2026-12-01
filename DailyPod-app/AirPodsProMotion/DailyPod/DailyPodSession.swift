//
//  DailyPodSession.swift
//  AirPodsProMotion
//
//  상태 전환 규칙 (화면·타이머·센서·알람과 분리해 단위 테스트가 가능하다).
//  센서 값, 시간 경과, 사용자 조작, 연결 변화를 입력받아 상태를 바꾸고,
//  밖에서 해야 할 일을 `DailyPodEffect`로 돌려준다. 상태 전환에 쓰는 시각은 밖에서 넣는다.
//

import Foundation
import Observation

/// 세션이 쓰는 기준값
struct DailyPodConfig {
    var nodWindow: TimeInterval
    var nodLimit: Int
    var calibration: TimeInterval
    var alert1: TimeInterval
    var gap: TimeInterval
    var extraDetection: TimeInterval
    var stillLimit: TimeInterval

    /// `DailyPodRules`(사용자 설정 포함)의 지금 값
    static var current: DailyPodConfig {
        DailyPodConfig(nodWindow: DailyPodRules.nodWindow,
                       nodLimit: DailyPodRules.nodLimit,
                       calibration: DailyPodRules.calibrationSeconds,
                       alert1: DailyPodRules.alert1Seconds,
                       gap: DailyPodRules.gapSeconds,
                       extraDetection: DailyPodRules.extraDetectionSeconds,
                       stillLimit: DailyPodRules.stillLimitSeconds)
    }
}

/// 세션 밖에서 해야 할 일. 돌려준 순서대로 실행한다
enum DailyPodEffect: Equatable {
    case ringAlarmNow
    case scheduleNapAlarm(TimeInterval)
    case stopAlarm
    case playMissionMusic
    case showDisconnectWarning
    case clearDisconnectWarning
}

@Observable
final class DailyPodSession {
    private(set) var phase: DailyPodPhase = .idle
    /// 마지막 `tick` 시각. 화면에 보이는 남은 시간은 이 값을 기준으로 한다
    private(set) var now = Date()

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
    /// 모니터링 중 AirPods 연결이 끊긴 상태
    private(set) var airPodsDisconnected = false

    /// 화면 확인용 미리보기에서는 센서가 없으므로 끊김 판정을 끈다
    @ObservationIgnored var ignoresSensorSilence = false

    @ObservationIgnored private let config: () -> DailyPodConfig
    @ObservationIgnored private var lastSampleAt = Date.distantPast
    @ObservationIgnored private var napAlarmScheduled = false
    /// 알람은 울렸지만 아직 소리가 시작되지 않은 짧은 준비 구간. 소리가 시작될 때부터 1차 알림 10초를 센다
    @ObservationIgnored private var alertPending = false
    @ObservationIgnored private var baselinePitch = 0.0
    @ObservationIgnored private var baselineRoll = 0.0
    @ObservationIgnored private var calibrationSamples: [(pitch: Double, roll: Double)] = []
    @ObservationIgnored private var excursionStart: [Date?] = [nil, nil, nil, nil]
    @ObservationIgnored private var excursionPeak = [0.0, 0.0, 0.0, 0.0]
    @ObservationIgnored private var nodDetector = NodDetector()
    @ObservationIgnored private var movementDetector = MovementDetector()
    @ObservationIgnored private var missionLastSample: Date?

    init(config: @escaping () -> DailyPodConfig = { .current }) {
        self.config = config
    }

    // MARK: 파생 값

    var nodCount: Int { NodWindow.count(nodTimes, at: now, window: config().nodWindow) }

    /// 모니터링 시작 직후 3초 동안 정면 기준을 자동으로 잡는 중인지
    var isCalibrating: Bool { phase == .monitoring && now < calibrationEnd }
    var calibrationSecondsLeft: Int { Int(max(0, calibrationEnd.timeIntervalSince(now)).rounded(.up)) }

    var monitoringElapsed: TimeInterval { now.timeIntervalSince(monitoringStart) }
    var napRemaining: TimeInterval { max(0, napEnd.timeIntervalSince(now)) }
    var alert1Remaining: TimeInterval { max(0, alert1End.timeIntervalSince(now)) }
    var gapRemaining: TimeInterval { max(0, gapEnd.timeIntervalSince(now)) }
    var extraRemaining: TimeInterval { max(0, extraEnd.timeIntervalSince(now)) }

    var missionTargetRoll: Double {
        missionStepIndex < DailyPodRules.missionSteps.count ? DailyPodRules.missionSteps[missionStepIndex].targetRoll : 0
    }

    // MARK: 시작 / 종료

    /// AirPods가 연결돼 있지 않으면 시작하지 않는다
    func start(airPodsConnected: Bool, at time: Date) -> [DailyPodEffect] {
        guard airPodsConnected else { return [] }
        monitoringStart = time
        calibrationEnd = time.addingTimeInterval(config().calibration)
        nodTimes = []
        stillSeconds = 0
        calibrationSamples = []
        nodDetector.reset()
        movementDetector.reset()
        phase = .monitoring
        airPodsDisconnected = false
        lastSampleAt = time   // 시작 직후 몇 초는 센서가 들어오길 기다려 준다
        return []
    }

    func stop() -> [DailyPodEffect] {
        airPodsDisconnected = false
        nodTimes = []
        phase = .idle
        alertPending = false
        napAlarmScheduled = false
        return [.clearDisconnectWarning, .stopAlarm]
    }

    // MARK: AirPods 연결 끊김

    func connectionChanged(_ connected: Bool, at time: Date) -> [DailyPodEffect] {
        guard phase != .idle else { return [] }
        if !connected {
            guard !airPodsDisconnected else { return [] }
            airPodsDisconnected = true
            return [.showDisconnectWarning]
        }
        guard airPodsDisconnected else { return [] }
        airPodsDisconnected = false
        // 다시 연결되면 정자세 기준을 새로 잡고 이어서 감지한다
        calibrationEnd = time.addingTimeInterval(config().calibration)
        calibrationSamples = []
        nodDetector.reset()
        movementDetector.reset()
        return [.clearDisconnectWarning]
    }

    // MARK: 센서 값

    func sensor(_ d: SensorData, at time: Date) -> [DailyPodEffect] {
        lastSampleAt = time
        var effects = airPodsDisconnected ? connectionChanged(true, at: time) : []
        switch phase {
        case .monitoring:
            if isCalibrating {
                calibrationSamples.append((d.pitch, d.roll))
                baselinePitch = calibrationSamples.map(\.pitch).reduce(0, +) / Double(calibrationSamples.count)
                baselineRoll = calibrationSamples.map(\.roll).reduce(0, +) / Double(calibrationSamples.count)
                return effects
            }
            effects += detectNod(d, at: time)
        case .extraDetection:
            effects += detectNod(d, at: time)
            // 추가 탐지의 미동 시간은 움직임이 확인되면 초기화한다
            if movementDetector.isMoving(pitch: d.pitch, acceleration: d.acceleration) { stillSeconds = 0 }
        case .mission:
            effects += judgeMission(d)
        default:
            break   // 쪽잠·알림·안내 중에는 감지를 멈춘다
        }
        return effects
    }

    /// 정면 기준보다 `nodDegrees` 이상 기울었다가 `nodReturnDegrees` 안으로 돌아오면 1회.
    /// 앞으로 숙이는 것뿐 아니라 뒤로 젖히거나 좌우로 떨어지는 것도 같은 방식으로 센다
    private func detectNod(_ d: SensorData, at time: Date) -> [DailyPodEffect] {
        let forward = (d.pitch - baselinePitch) * DailyPodRules.nodPitchSign
        let roll = d.roll - baselineRoll
        #if DEBUG
        logExcursions([forward, -forward, roll, -roll], d.timestamp)   // 앞, 뒤, 오른쪽, 왼쪽
        #endif
        return nodDetector.update(forward: forward, roll: roll) ? registerNod(at: time) : []
    }

    private func registerNod(at time: Date) -> [DailyPodEffect] {
        guard !alertPending, phase == .monitoring || phase == .extraDetection else { return [] }
        nodTimes.append(time)
        pruneNods()
        guard nodCount >= config().nodLimit else { return [] }
        return phase == .extraDetection ? startMission() : startAlert1()
    }

    private func pruneNods() {
        nodTimes = NodWindow.recent(nodTimes, at: now, window: config().nodWindow)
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

    // MARK: 쪽잠

    /// 알람 권한이 없으면 예약하지 않고, 끝나는 시각에 `tick`이 바로 울린다
    func startNap(minutes: Int, alarmAuthorized: Bool, at time: Date) -> [DailyPodEffect] {
        guard phase == .monitoring else { return [] }
        let duration = TimeInterval(minutes * 60)
        nodTimes = []
        napEnd = time.addingTimeInterval(duration)
        napAlarmScheduled = alarmAuthorized
        phase = .napping
        return alarmAuthorized ? [.scheduleNapAlarm(duration)] : [.stopAlarm]
    }

    func cancelNap() -> [DailyPodEffect] {
        guard phase == .napping else { return [] }
        alertPending = false
        napAlarmScheduled = false
        phase = .monitoring
        return [.stopAlarm]
    }

    // MARK: 1차 알림 → 추가 탐지 / 미션

    /// 알람을 울린다. 알림음이 시작되면 `alarmSoundBegan`이 1차 알림 단계로 넘긴다
    private func startAlert1() -> [DailyPodEffect] {
        guard !alertPending else { return [] }
        alertPending = true
        return [.ringAlarmNow]
    }

    /// 알림음이 실제로 시작된 순간 1차 알림 화면과 10초 카운트다운을 시작한다
    func alarmSoundBegan(at time: Date) -> [DailyPodEffect] {
        guard phase == .monitoring || phase == .extraDetection || phase == .napping else { return [] }
        alertPending = false
        napAlarmScheduled = false
        alert1End = time.addingTimeInterval(config().alert1)
        phase = .alert1
        return []
    }

    /// 잠금·홈 화면에서 시스템 알람을 끈 경우 = 앱의 X 버튼과 같다
    func systemAlarmDismissed(at time: Date) -> [DailyPodEffect] {
        var effects: [DailyPodEffect] = []
        if alertPending || phase == .napping { effects += alarmSoundBegan(at: time) }
        return effects + dismissAlert(at: time)
    }

    /// X 버튼 또는 시스템 알람 끄기
    func dismissAlert(at time: Date) -> [DailyPodEffect] {
        guard phase == .alert1 else { return [] }
        nodTimes = []
        stillSeconds = 0
        extraEnd = time.addingTimeInterval(config().extraDetection)
        phase = .extraDetection
        return [.stopAlarm]
    }

    // MARK: 미션

    private func startMission() -> [DailyPodEffect] {
        missionStepIndex = 0
        missionStepProgress = 0
        missionRoll = 0
        missionLastSample = nil
        phase = .mission
        return [.stopAlarm, .playMissionMusic]
    }

    /// 목표 roll 근처에서 자세를 유지한 시간만큼 단계 진행도를 올린다. 벗어나면 그 단계는 처음부터
    private func judgeMission(_ d: SensorData) -> [DailyPodEffect] {
        guard missionStepIndex < DailyPodRules.missionSteps.count else { return [] }
        let roll = (d.roll - baselineRoll) * DailyPodRules.missionRollSign
        let step = DailyPodRules.missionSteps[missionStepIndex]
        let ok = abs(roll - step.targetRoll) <= DailyPodRules.missionToleranceDegrees
        let dt = max(0, min(0.2, d.timestamp.timeIntervalSince(missionLastSample ?? d.timestamp)))
        missionLastSample = d.timestamp
        missionRoll = roll
        missionStepProgress = ok ? missionStepProgress + dt : 0
        guard missionStepProgress >= step.seconds else { return [] }
        missionStepProgress = 0
        missionStepIndex += 1
        guard missionStepIndex >= DailyPodRules.missionSteps.count else { return [] }
        phase = .missionDone
        return [.stopAlarm]   // 미션이 끝나면 음악도 바로 멈춘다
    }

    func finishMission(at time: Date) -> [DailyPodEffect] {
        nodTimes = []
        stillSeconds = 0
        monitoringStart = time
        phase = .monitoring
        return []
    }

    // MARK: 시간 진행

    func tick(at time: Date) -> [DailyPodEffect] {
        let previous = now
        now = time
        let dt = now.timeIntervalSince(previous)
        var effects: [DailyPodEffect] = []
        // AirPods를 귀에서 빼면 연결 끊김 신호가 안 오고 센서 값만 끊긴다
        if phase != .idle, !airPodsDisconnected, !ignoresSensorSilence, now.timeIntervalSince(lastSampleAt) > 2 {
            effects += connectionChanged(false, at: time)
        }

        switch phase {
        case .monitoring:
            pruneNods()
        case .napping:
            if now >= napEnd {
                if !napAlarmScheduled {
                    effects += startAlert1()                    // 예약된 알람이 없으면 지금 울린다
                } else if now >= napEnd.addingTimeInterval(6) {
                    effects += alarmSoundBegan(at: time)        // 알람 신호가 오지 않으면 화면이라도 넘긴다
                }
            }
        case .alert1:
            if now >= alert1End {
                effects.append(.stopAlarm)   // 1차 알림 10초가 끝나면 알림음도 멈춘다
                gapEnd = now.addingTimeInterval(config().gap)
                phase = .gap
            }
        case .gap:
            if now >= gapEnd { effects += startMission() }
        case .extraDetection:
            pruneNods()
            stillSeconds += dt
            if stillSeconds >= config().stillLimit {
                effects += startMission()
            } else if now >= extraEnd {
                nodTimes = []
                stillSeconds = 0
                phase = .monitoring
            }
        default:
            break
        }
        return effects
    }

    #if DEBUG
    /// 화면 확인용: 센서 없이 특정 화면 상태를 만든다 (`-dp-screen`, `-dp-mission` 실행 인자)
    func loadPreview(_ screen: String, napRemaining: TimeInterval = 14 * 60 + 12) {
        let time = Date()
        monitoringStart = time.addingTimeInterval(-754)
        calibrationEnd = monitoringStart
        switch screen {
        case "monitor": phase = .monitoring; nodTimes = [time, time]
        case "extra": phase = .extraDetection; extraEnd = time.addingTimeInterval(640); stillSeconds = 215; nodTimes = [time]
        case "alert": phase = .alert1; alert1End = time.addingTimeInterval(7)
        case "gap": phase = .gap; gapEnd = time.addingTimeInterval(2)
        case "nap": phase = .napping; napEnd = time.addingTimeInterval(napRemaining)
        case "done": phase = .missionDone
        case "mission":
            monitoringStart = time
            missionStepIndex = 0
            missionStepProgress = 1.2
            missionRoll = 14
            phase = .mission
        default: break
        }
    }
    #endif
}
