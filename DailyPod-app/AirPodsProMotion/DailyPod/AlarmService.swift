//
//  AlarmService.swift
//  AirPodsProMotion
//
//  1차 알림과 쪽잠 종료를 iOS 시스템 알람(AlarmKit)으로 울린다.
//  앱이 백그라운드이거나 화면이 잠겨 있어도 울리고, 사용자가 시스템 알람을 끄면 `onDismissed`가 호출된다.
//

import SwiftUI
import AlarmKit
import AVFoundation
import AudioToolbox

struct DailyPodAlarmData: AlarmMetadata {}

/// AirPods로만 들리는 알림음. 폰 스피커로는 나가지 않는다.
@MainActor
final class EarTonePlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var task: Task<Void, Never>?
    /// 모니터링 중 무음을 계속 틀어 두는 상태. iOS는 오디오를 쓰는 앱만 백그라운드(화면 꺼짐)에서 소리를 낼 수 있게 한다
    private var standby = false

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: Self.format)
        // 시스템 알람 등이 오디오를 가져가 멈추면 기다리지 않고 바로 복구한다
        let center = NotificationCenter.default
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recover() }
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            if (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue {
                MainActor.assumeIsolated { self?.interruptionBegan = true }
            }
            // 중단이 끝나면 오디오 세션을 다시 켜야 소리를 낼 수 있다
            EarTonePlayer.reactivate()
            MainActor.assumeIsolated { self?.recover() }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.applyOutputGate()
                self?.pullBackToAirPods()
                self?.recover()
            }
        }
    }

    /// 알람이 울리면 iOS가 출력을 폰 스피커로 돌린다. 그때 AirPods 출력을 다시 요구하는지
    nonisolated(unsafe) static var preferBluetooth = false

    nonisolated static func applyCategory(_ session: AVAudioSession) {
        if DPSettings.demoSpeaker {
            // 발표용: AirPods를 끼고 있어도 소리는 폰 스피커로
            try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
            try? session.overrideOutputAudioPort(.speaker)
        } else if preferBluetooth {
            try? session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .mixWithOthers])
        } else {
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
        // 녹음 가능한 카테고리에서도 진동이 울리게 한다
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    }

    private nonisolated static let earTypes: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones]

    /// 이어폰이 아니면 소리를 끈다. 폰 스피커는 쓰지 않는다 (발표용 스피커 설정을 켠 경우만 예외)
    @discardableResult
    private func applyOutputGate() -> Bool {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let audible = DPSettings.demoSpeaker || outputs.contains { Self.earTypes.contains($0.portType) }
        engine.mainMixerNode.outputVolume = audible ? 1 : 0
        return audible
    }

    /// 출력이 스피커로 바뀌었으면 AirPods로 되돌려 달라고 요청한다
    private func pullBackToAirPods() {
        guard !DPSettings.demoSpeaker else { return }
        let session = AVAudioSession.sharedInstance()
        let onSpeaker = session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
        guard onSpeaker, interruptionBegan || toneActive else { return }
        if !Self.preferBluetooth {
            Self.preferBluetooth = true
            Self.applyCategory(session)
            try? session.setActive(true)
        }
        if session.currentRoute.outputs.contains(where: { $0.portType == .builtInSpeaker }),
           let bt = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) {
            try? session.setPreferredInput(bt)
        }
    }

    /// 알람이 오디오를 가져가는 중단이 시작됐는지 (소리는 이 중단이 시작된 뒤에 켜야 바로 끊기지 않는다)
    var interruptionBegan = false
    private var toneBuffer: AVAudioPCMBuffer?
    private var toneActive = false

    private func recover() {
        if toneActive, let buffer = toneBuffer {
            _ = Self.isEarphoneRoute()   // 세션 재활성화
            node.stop()
            do {
                if !engine.isRunning { try engine.start() }
                node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
                applyOutputGate()
                node.play()
            } catch { print("[EarTonePlayer] recover failed: \(error)") }
        } else {
            resumeSilence()
        }
    }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!

    /// 오디오 세션을 다시 켠다. 메인 스레드를 막지 않도록 백그라운드에서 실행한다
    nonisolated static func reactivate() {
        Task.detached {
            let session = AVAudioSession.sharedInstance()
            applyCategory(session)
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try? session.setActive(true)
        }
    }

    /// 현재 소리 출력이 블루투스 이어폰(AirPods)인지
    static func isEarphoneRoute() -> Bool {
        let session = AVAudioSession.sharedInstance()
        applyCategory(session)
        // 알람 같은 시스템 알림이 이 앱의 소리를 끊지 못하게 요청한다
        try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
        try? session.setActive(true)
        return session.currentRoute.outputs.contains { earTypes.contains($0.portType) }
    }

    /// 모니터링 시작 시 호출: 들리지 않는 무음을 틀어 오디오 세션을 계속 살려 둔다
    func startStandby() {
        standby = true
        _ = Self.isEarphoneRoute()   // 세션 활성화
        resumeSilence()
    }

    func stopStandby() {
        standby = false
        stop()
    }

    private func resumeSilence() {
        guard standby else { return }
        node.stop()
        do { if !engine.isRunning { try engine.start() } } catch { print("[EarTonePlayer] standby failed: \(error)"); return }
        guard let silence = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: 4410) else { return }
        silence.frameLength = 4410   // 0.1초 무음 (0으로 채워져 있다)
        node.scheduleBuffer(silence, at: nil, options: .loops, completionHandler: nil)
        node.play()
    }

    /// 오디오 엔진이 지금 시작되는지 확인하고, 되면 알림음을 시작한다 (시스템이 오디오를 쥐고 있는 동안은 false)
    func attemptStart() -> Bool {
        do { if !engine.isRunning { try engine.start() } } catch { EarTonePlayer.reactivate(); return false }
        guard engine.isRunning else { return false }
        applyOutputGate()
        play()
        return true
    }

    func play(after seconds: TimeInterval = 0, mission: Bool = false) {
        stop()
        task = Task { [weak self] in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled else { return }
            self?.start(mission: mission)   // 이 Task를 감시 Task로 교체한다
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        toneActive = false
        node.stop()
        if standby { resumeSilence() } else { engine.stop() }
    }

    /// 알림음을 시작하고, 중간에 멈추면 계속 다시 시작한다
    private func start(mission: Bool = false) {
        guard let buffer = (mission ? Self.makeMissionBuffer(format: Self.format) : Self.makeBuffer(format: Self.format)) else { return }
        toneBuffer = buffer
        toneActive = true
        task = Task { [weak self] in
            var started = false
            var mutedTicks = 0
            while !Task.isCancelled {
                guard let self else { return }
                // 소리가 나는 동안 계속 출력 경로를 확인한다. AirPods를 낀 채 출력만 폰으로 돌아간 경우에도
                // 아무 알림이 없지 않도록, 막힌 동안에는 진동하면서 AirPods로 되돌리기를 다시 시도한다
                if self.applyOutputGate() {
                    mutedTicks = 0
                } else {
                    if mutedTicks % 8 == 0 {   // 약 1.2초마다
                        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                        self.pullBackToAirPods()
                    }
                    mutedTicks += 1
                }
                if !started || !self.engine.isRunning || !self.node.isPlaying {
                    self.node.stop()
                    do {
                        if !self.engine.isRunning { try self.engine.start() }
                        self.node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
                        self.node.play()
                                                started = true
                    } catch { EarTonePlayer.reactivate() }
                }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    /// 스트레칭 미션 음악: 졸음을 깨우는 밝고 빠른 아르페지오 (약 3초짜리를 반복)
    private static func makeMissionBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let notes: [Double] = [0, 4, 7, 12, 7, 4, 7, 12, 2, 5, 9, 14, 9, 5, 9, 14]   // C5 기준 반음 간격
        let noteLength = 0.1875   // 160bpm 8분음표
        let noteFrames = Int(noteLength * rate)
        let total = noteFrames * notes.count
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)),
              let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(total)
        for (n, semitone) in notes.enumerated() {
            let freq = 523.25 * pow(2, semitone / 12)
            let accent: Double = n % 4 == 0 ? 1.0 : 0.75   // 박자마다 강세
            for i in 0..<noteFrames {
                let t = Double(i) / rate
                let attack = min(1, Double(i) / (0.005 * rate))
                let decay = exp(-t * 9)
                let wave = sin(2 * .pi * freq * t) + 0.35 * sin(4 * .pi * freq * t) + 0.15 * sin(6 * .pi * freq * t)
                data[n * noteFrames + i] = Float(0.55 * accent * attack * decay * wave)
            }
        }
        return buffer
    }

    /// 삐-삐- 패턴 (880Hz 0.25초, 쉼 0.15초, 880Hz 0.25초, 쉼 0.6초)
    private static func makeBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let beeps: [(on: Double, off: Double)] = [(0.25, 0.15), (0.25, 0.6)]
        let total = Int(beeps.reduce(0) { $0 + $1.on + $1.off } * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)),
              let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(total)
        var index = 0
        for beep in beeps {
            let onFrames = Int(beep.on * rate)
            for i in 0..<onFrames {
                let fade = min(1, Double(min(i, onFrames - i)) / (0.01 * rate))   // 클릭음 방지
                data[index + i] = Float(0.8 * fade * sin(2 * .pi * 880 * Double(i) / rate))
            }
            index += onFrames
            let offFrames = Int(beep.off * rate)
            for i in 0..<offFrames { data[index + i] = 0 }
            index += offFrames
        }
        return buffer
    }
}

@MainActor
final class AlarmService {
    /// 사용자가 시스템 알람(잠금·홈 화면)에서 알람을 끈 경우
    var onDismissed: (() -> Void)?
    /// 알림음이 실제로 시작된 순간(1차 알림 10초의 시작점)
    var onAlertBegan: (() -> Void)?

    private var currentID: UUID?
    private var sawAlerting = false
    private var observer: Task<Void, Never>?
    private var pendingAlert = false
    private var pendingEar = false
    private var fallbackTone: Task<Void, Never>?
    private var toneStart: Task<Void, Never>?
    private let ear = EarTonePlayer()

    init() {
        observer = Task { [weak self] in
            for await alarms in AlarmManager.shared.alarmUpdates {
                self?.handle(alarms)
            }
        }
    }

    deinit { observer?.cancel() }

    var isAuthorized: Bool { AlarmManager.shared.authorizationState == .authorized }

    /// 지금 바로 울린다 (꾸벅임 4회 → 1차 알림)
    func ringNow() { schedule(after: 1, title: "졸고 있어요!", countdownTitle: "곧 알림이 울려요") }

    /// `seconds` 뒤에 울린다 (쪽잠 종료)
    func ring(after seconds: TimeInterval) { schedule(after: seconds, title: "쪽잠 끝! 일어나요", countdownTitle: "쪽잠 중") }

    func stop() {
        pendingAlert = false
        fallbackTone?.cancel()
        toneStart?.cancel()
        ear.stop()
        guard let id = currentID else { return }
        currentID = nil
        sawAlerting = false
        try? AlarmManager.shared.stop(id: id)
        try? AlarmManager.shared.cancel(id: id)
    }

    /// 1차 알림음을 다시 낸다 (알림 중에 AirPods를 다시 착용했을 때)
    func playAlertSound() {
        EarTonePlayer.preferBluetooth = false
        _ = EarTonePlayer.isEarphoneRoute()
        ear.play()
    }

    /// 스트레칭 미션 동안 AirPods로 깨우는 음악을 반복해서 튼다 (`stop()`으로 바로 멈춘다)
    func playMissionMusic() {
        EarTonePlayer.preferBluetooth = false
        _ = EarTonePlayer.isEarphoneRoute()   // 오디오 세션 설정을 다시 적용한다 (발표용 스피커 설정 포함)
        ear.play(mission: true)
    }

    func startStandby() { ear.startStandby() }
    func stopStandby() { ear.stopStandby() }

    func stopAll() {
        ear.stop()
        stop()
    }

    private func schedule(after seconds: TimeInterval, title: LocalizedStringResource, countdownTitle: LocalizedStringResource) {
        stop()
        EarTonePlayer.preferBluetooth = false
        guard isAuthorized else { onAlertBegan?(); return }   // 알람 권한이 없으면 앱 화면만 띄운다
        // 알림음은 이어폰으로만 낸다. AirPods가 없으면 소리 없이 진동으로 알린다 (`applyOutputGate`)
        // 발표용 설정이 켜져 있으면 AirPods를 끼고 있어도 알람키트가 폰 스피커로 울린다
        let earMode = !DPSettings.demoSpeaker
        if earMode { _ = EarTonePlayer.isEarphoneRoute() }   // 오디오 세션 준비
        if earMode && seconds <= 1 && UIApplication.shared.applicationState == .active {
            // 앱이 켜져 있으면 앱 안의 X 버튼으로 끌 수 있으므로 시스템 알람 없이 소리만 낸다 (끊김 없음)
            ear.play()
            onAlertBegan?()
            return
        }
        // 알람이 울리기 시작하면 iOS가 약 1.5초 동안 앱의 오디오를 끊는다. 그 구간을 지난 뒤에 소리를 켜고,
        // 소리가 시작되는 시점부터 1차 알림 10초를 센다
        pendingAlert = true
        pendingEar = earMode
        ear.interruptionBegan = false
        fallbackTone = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds + 4))
            guard !Task.isCancelled else { return }
            self?.alarmDidStartAlerting()
        }
        let id = UUID()
        currentID = id
        let alert = AlarmPresentation.Alert(title: title)
        let countdown = AlarmPresentation.Countdown(title: countdownTitle)
        let attributes = AlarmAttributes<DailyPodAlarmData>(
            presentation: AlarmPresentation(alert: alert, countdown: countdown),
            tintColor: Color(red: 0.56, green: 0.83, blue: 1.0))
        let configuration = AlarmManager.AlarmConfiguration<DailyPodAlarmData>.timer(
            duration: max(1, seconds), attributes: attributes,
            sound: earMode ? .named("silence.caf") : .default)
        Task {
            do { _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration) }
            catch { print("[AlarmService] schedule failed: \(error)") }
        }
    }

    /// 알람이 울리기 시작했다 (또는 신호가 안 와서 대기 시간이 지났다)
    private func alarmDidStartAlerting() {
        guard pendingAlert else { return }
        pendingAlert = false
        if pendingEar {
            toneStart = Task { [weak self] in
                // 오디오가 다시 열리는 순간 바로 소리를 켠다 (0.1초마다 확인, 최대 4초)
                // iOS의 오디오 중단이 시작되길 먼저 기다린다 (최대 2.5초)
                for _ in 0..<25 where self?.ear.interruptionBegan == false {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                for _ in 0..<36 {
                    guard !Task.isCancelled, let self else { return }
                    if self.ear.attemptStart() { self.onAlertBegan?(); return }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                guard !Task.isCancelled, let self else { return }
                self.ear.play()
                self.onAlertBegan?()
            }
        } else {
            onAlertBegan?()
        }
    }

    /// 울리던 알람이 목록에서 사라지면 사용자가 끈 것으로 본다
    private func handle(_ alarms: [Alarm]) {
        guard let id = currentID else { return }
        if let alarm = alarms.first(where: { $0.id == id }) {
            if alarm.state == .alerting {
                sawAlerting = true
                alarmDidStartAlerting()
            }
        } else if sawAlerting {
            currentID = nil
            sawAlerting = false
            onDismissed?()
        }
    }
}
