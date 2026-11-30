//
//  DailyPodSessionTests.swift
//  단위 테스트 대상: AirPodsProMotion/DailyPod/DailyPodSession.swift
//  입력(센서 값, 시간 경과, 조작, 연결 변화)을 넣고 상태와 해야 할 일(effect)을 확인한다.
//  실제로 기다리지 않고 시각을 직접 넣는다.
//

import XCTest
@testable import AirPodsProMotion

/// 가짜 시계로 세션을 움직인다
private final class Driver {
    var time = Date(timeIntervalSinceReferenceDate: 1_000_000)
    let session: DailyPodSession
    /// 지금까지 나온 effect
    var effects: [DailyPodEffect] = []

    init() {
        var config = DailyPodConfig.current
        config.nodWindow = 120
        config.nodLimit = 4
        config.stillLimit = 600
        config.extraDetection = 900
        let fixed = config
        session = DailyPodSession(config: { fixed })
        _ = session.tick(at: time)
    }

    func take() -> [DailyPodEffect] {
        defer { effects = [] }
        return effects
    }

    /// `seconds` 동안 0.1초마다 센서 값과 tick을 넣는다
    func run(_ seconds: Double, pitch: Double = 0, roll: Double = 0, acceleration: Double = 0, sensor: Bool = true) {
        for _ in 0..<Int((seconds * 10).rounded()) {
            time += 0.1
            if sensor { send(pitch: pitch, roll: roll, acceleration: acceleration) }
            effects += session.tick(at: time)
        }
    }

    func send(pitch: Double, roll: Double = 0, acceleration: Double = 0) {
        let data = SensorData(pitch: pitch, roll: roll, yaw: 0, acceleration: acceleration, timestamp: time)
        effects += session.sensor(data, at: time)
    }

    /// 정면(0도)으로 보정까지 마친다
    func startMonitoring() {
        effects += session.start(airPodsConnected: true, at: time)
        run(3.2)
        effects = []
    }

    /// 앞으로 숙였다 돌아오기. 숙이는 방향의 pitch 부호는 음수다
    func nod(_ count: Int = 1) {
        for _ in 0..<count {
            run(0.1, pitch: -25)
            run(0.1)
        }
    }

    /// 꾸벅임 4회 → 알림음 시작 → 1차 알림
    func reachAlert() {
        startMonitoring()
        nod(4)
        effects += session.alarmSoundBegan(at: time)
        effects = []
    }
}

final class DailyPodSessionTests: XCTestCase {

    // MARK: 모니터링

    func test_AirPods가_연결돼_있지_않으면_시작하지_않는다() {
        let d = Driver()
        XCTAssertEqual(d.session.start(airPodsConnected: false, at: d.time), [])
        XCTAssertEqual(d.session.phase, .idle)
        _ = d.session.start(airPodsConnected: true, at: d.time)    // 연결하면 시작할 수 있다
        XCTAssertEqual(d.session.phase, .monitoring)
    }

    func test_시작하면_모니터링이고_3초_동안_보정한다() {
        let d = Driver()
        d.effects += d.session.start(airPodsConnected: true, at: d.time)
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertTrue(d.session.isCalibrating)
        d.run(3.2)
        XCTAssertFalse(d.session.isCalibrating)
    }

    func test_보정한_자세를_기준으로_꾸벅임을_센다() {
        let d = Driver()
        _ = d.session.start(airPodsConnected: true, at: d.time)
        d.run(3.2, pitch: -30)                  // 30도 숙인 자세가 정면
        d.run(0.1, pitch: -55)
        d.run(0.1, pitch: -30)
        XCTAssertEqual(d.session.nodCount, 1)
    }

    func test_뒤로_젖히거나_좌우로_기울였다_돌아오면_세지_않는다() {
        let d = Driver()
        d.startMonitoring()
        for (pitch, roll) in [(25.0, 0.0), (0.0, 25.0), (0.0, -25.0)] {
            d.run(0.1, pitch: pitch, roll: roll)
            d.run(0.1)
        }
        XCTAssertEqual(d.session.nodCount, 0)
    }

    func test_네_번_꾸벅이면_알람을_울리고_알림음이_시작되면_1차_알림() {
        let d = Driver()
        d.startMonitoring()
        d.nod(3)
        XCTAssertEqual(d.take(), [])
        d.nod()
        XCTAssertEqual(d.take(), [.ringAlarmNow])
        XCTAssertEqual(d.session.phase, .monitoring)    // 소리가 시작되기 전까지
        _ = d.session.alarmSoundBegan(at: d.time)
        XCTAssertEqual(d.session.phase, .alert1)
        XCTAssertEqual(d.session.alert1Remaining, 10, accuracy: 0.2)
    }

    func test_2분이_지난_꾸벅임은_세지_않는다() {
        let d = Driver()
        d.startMonitoring()
        d.nod(3)
        d.run(121)
        d.nod()
        XCTAssertEqual(d.session.nodCount, 1)
        XCTAssertEqual(d.take(), [])
    }

    // MARK: 1차 알림 → 추가 탐지 / 미션

    func test_알림을_끄면_추가_탐지() {
        let d = Driver()
        d.reachAlert()
        XCTAssertEqual(d.session.dismissAlert(at: d.time), [.stopAlarm])
        XCTAssertEqual(d.session.phase, .extraDetection)
        XCTAssertEqual(d.session.nodCount, 0)
        XCTAssertEqual(d.session.extraRemaining, 900, accuracy: 0.2)
    }

    func test_알림을_끄지_않으면_10초_뒤_안내_3초_뒤_미션() {
        let d = Driver()
        d.reachAlert()
        d.run(10.1)
        XCTAssertEqual(d.session.phase, .gap)
        XCTAssertEqual(d.take(), [.stopAlarm])
        d.run(3.1)
        XCTAssertEqual(d.session.phase, .mission)
        XCTAssertEqual(d.take(), [.stopAlarm, .playMissionMusic])
    }

    func test_추가_탐지_중_다시_네_번_꾸벅이면_바로_미션() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.nod(4)
        XCTAssertEqual(d.session.phase, .mission)
        XCTAssertEqual(d.take(), [.stopAlarm, .playMissionMusic])
    }

    func test_추가_탐지_중_10분_움직임이_없으면_미션() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(599)
        XCTAssertEqual(d.session.phase, .extraDetection)
        d.run(2)
        XCTAssertEqual(d.session.phase, .mission)
    }

    func test_움직이면_미동_시간이_초기화되고_15분_뒤_모니터링() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(500)
        d.run(0.1, acceleration: 0.2)
        XCTAssertLessThan(d.session.stillSeconds, 1)
        d.run(401)
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertEqual(d.session.stillSeconds, 0)
    }

    func test_시스템_알람을_끄면_X와_같다() {
        let d = Driver()
        d.startMonitoring()
        d.nod(4)                                          // 알림음 시작 신호 전
        _ = d.session.systemAlarmDismissed(at: d.time)
        XCTAssertEqual(d.session.phase, .extraDetection)
    }

    // MARK: 미션

    func test_미션_4단계를_마치면_완료하고_이어가기를_누르면_모니터링() {
        let d = Driver()
        d.reachAlert()
        d.run(13.3)
        XCTAssertEqual(d.session.phase, .mission)
        _ = d.take()
        for (roll, seconds) in [(28.6, 3.3), (0.0, 1.8), (-28.6, 3.3), (0.0, 1.8)] {
            d.run(seconds, roll: roll)
        }
        XCTAssertEqual(d.session.phase, .missionDone)
        XCTAssertEqual(d.take(), [.stopAlarm])
        _ = d.session.finishMission(at: d.time)
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertEqual(d.session.nodCount, 0)
    }

    func test_목표_자세를_벗어나면_그_단계는_처음부터() {
        let d = Driver()
        d.reachAlert()
        d.run(13.3)
        d.run(2, roll: 28.6)
        XCTAssertGreaterThan(d.session.missionStepProgress, 1.5)
        d.run(0.2)
        XCTAssertEqual(d.session.missionStepProgress, 0)
        XCTAssertEqual(d.session.missionStepIndex, 0)
    }

    // MARK: 쪽잠

    func test_쪽잠은_알람을_예약하고_끝나면_1차_알림() {
        let d = Driver()
        d.startMonitoring()
        XCTAssertEqual(d.session.startNap(minutes: 1, alarmAuthorized: true, at: d.time), [.scheduleNapAlarm(60)])
        XCTAssertEqual(d.session.phase, .napping)
        d.run(60)
        _ = d.session.alarmSoundBegan(at: d.time)
        XCTAssertEqual(d.session.phase, .alert1)
    }

    func test_알람_신호가_오지_않으면_6초_뒤_화면을_넘긴다() {
        let d = Driver()
        d.startMonitoring()
        _ = d.session.startNap(minutes: 1, alarmAuthorized: true, at: d.time)
        d.run(65.5)
        XCTAssertEqual(d.session.phase, .napping)
        d.run(1)
        XCTAssertEqual(d.session.phase, .alert1)
    }

    func test_알람_권한이_없으면_쪽잠이_끝날_때_바로_울린다() {
        let d = Driver()
        d.startMonitoring()
        XCTAssertEqual(d.session.startNap(minutes: 1, alarmAuthorized: false, at: d.time), [.stopAlarm])
        d.run(60.2)
        XCTAssertEqual(d.take(), [.ringAlarmNow])
    }

    func test_쪽잠_중에는_꾸벅임을_세지_않고_취소하면_모니터링() {
        let d = Driver()
        d.startMonitoring()
        d.nod(2)
        _ = d.session.startNap(minutes: 10, alarmAuthorized: true, at: d.time)
        d.nod(4)
        XCTAssertEqual(d.session.nodCount, 0)
        XCTAssertEqual(d.session.cancelNap(at: d.time), [.stopAlarm])
        XCTAssertEqual(d.session.phase, .monitoring)
    }

    func test_추가_탐지_중에_쪽잠을_시작하면_추가_탐지가_끝나고_기록이_초기화된다() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(100)                      // 미동 시간이 쌓인다
        d.nod(2)
        XCTAssertTrue(d.session.canStartNap)
        XCTAssertEqual(d.session.startNap(minutes: 20, alarmAuthorized: true, at: d.time), [.scheduleNapAlarm(1200)])
        XCTAssertEqual(d.session.phase, .napping)
        XCTAssertEqual(d.session.nodCount, 0)
        XCTAssertEqual(d.session.stillSeconds, 0)
        d.run(900)                      // 원래 추가 탐지가 끝날 시각이 지나도 쪽잠이 이어진다
        XCTAssertEqual(d.session.phase, .napping)
        _ = d.session.cancelNap(at: d.time)
        XCTAssertEqual(d.session.phase, .monitoring)
    }

    func test_숙인_채_쪽잠을_시작했다_취소해도_고개를_들_때_세지_않는다() {
        let d = Driver()
        d.startMonitoring()
        d.run(0.1, pitch: -25)          // 숙인 상태
        _ = d.session.startNap(minutes: 10, alarmAuthorized: true, at: d.time)
        _ = d.session.cancelNap(at: d.time)
        d.run(0.1)
        XCTAssertEqual(d.session.nodCount, 0)
    }

    func test_모니터링을_시작하지_않으면_쪽잠을_시작할_수_없다() {
        let d = Driver()
        XCTAssertFalse(d.session.canStartNap)
        XCTAssertEqual(d.session.startNap(minutes: 10, alarmAuthorized: true, at: d.time), [])
        XCTAssertEqual(d.session.phase, .idle)
    }

    // MARK: 복귀와 재보정

    /// 알림을 두어 미션을 시작하고 4단계를 마친다
    private func reachMissionDone(_ d: Driver) {
        d.reachAlert()
        d.run(13.3)
        for (roll, seconds) in [(28.6, 3.3), (0.0, 1.8), (-28.6, 3.3), (0.0, 1.8)] {
            d.run(seconds, roll: roll)
        }
    }

    /// 쪽잠 1분이 끝나 1차 알림이 울리는 상태
    private func reachNapAlert(_ d: Driver) {
        d.startMonitoring()
        _ = d.session.startNap(minutes: 1, alarmAuthorized: true, at: d.time)
        d.run(60)
        _ = d.session.alarmSoundBegan(at: d.time)
    }

    func test_미션을_마치면_2초_뒤_자동으로_모니터링에_돌아와_보정한다() {
        let d = Driver()
        reachMissionDone(d)                 // 마지막 단계를 마치고 0.3초쯤 지난 상태
        XCTAssertEqual(d.session.phase, .missionDone)
        d.run(1.2)
        XCTAssertEqual(d.session.phase, .missionDone)
        d.run(0.7)
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertTrue(d.session.isCalibrating)
    }

    func test_이어가기를_눌러_먼저_돌아오면_다시_보정하지_않는다() {
        let d = Driver()
        reachMissionDone(d)
        _ = d.session.finishMission(at: d.time)
        d.run(3.3)
        _ = d.session.finishMission(at: d.time)     // 이미 돌아온 뒤의 호출
        XCTAssertFalse(d.session.isCalibrating)
    }

    func test_보정_중에는_꾸벅임을_세지_않고_새_자세가_기준이_된다() {
        let d = Driver()
        d.startMonitoring()
        _ = d.session.startNap(minutes: 10, alarmAuthorized: true, at: d.time)
        _ = d.session.cancelNap(at: d.time)
        XCTAssertTrue(d.session.isCalibrating)
        d.run(3.2, pitch: -30)              // 30도 숙인 자세가 새 정면
        XCTAssertEqual(d.session.nodCount, 0)
        d.run(0.1, pitch: -55)
        d.run(0.1, pitch: -30)
        XCTAssertEqual(d.session.nodCount, 1)
    }

    func test_쪽잠_알림을_끄면_보정한_뒤_15분_추가_탐지() {
        let d = Driver()
        reachNapAlert(d)
        _ = d.session.dismissAlert(at: d.time)
        XCTAssertEqual(d.session.phase, .extraDetection)
        XCTAssertTrue(d.session.isCalibrating)
        d.run(2.9, pitch: -30)
        XCTAssertEqual(d.session.stillSeconds, 0)                       // 보정 중에는 세지 않는다
        XCTAssertEqual(d.session.extraRemaining, 900, accuracy: 0.2)
        d.run(10.1, pitch: -30)
        XCTAssertEqual(d.session.stillSeconds, 10, accuracy: 0.3)
        XCTAssertEqual(d.session.extraRemaining, 890, accuracy: 0.3)
        d.run(0.1, pitch: -55)                                          // 새 기준에서 꾸벅임
        d.run(0.1, pitch: -30)
        XCTAssertEqual(d.session.nodCount, 1)
    }

    func test_쪽잠_알람을_시스템_화면에서_꺼도_보정한_뒤_추가_탐지() {
        let d = Driver()
        d.startMonitoring()
        _ = d.session.startNap(minutes: 1, alarmAuthorized: true, at: d.time)
        d.run(60)
        _ = d.session.systemAlarmDismissed(at: d.time)      // 알림음 시작 신호 전에 끔
        XCTAssertEqual(d.session.phase, .extraDetection)
        d.run(0.2)
        XCTAssertTrue(d.session.isCalibrating)
    }

    func test_모니터링_알림을_끄면_보정_없이_추가_탐지() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(0.2)
        XCTAssertFalse(d.session.isCalibrating)
    }

    func test_쪽잠_알림에_반응이_없으면_안내_3초_동안_보정하고_그_기준으로_미션() {
        let d = Driver()
        reachNapAlert(d)
        d.run(10.1, roll: 20)
        XCTAssertEqual(d.session.phase, .gap)
        XCTAssertTrue(d.session.isCalibrating)
        d.run(3.1, roll: 20)                // 20도 기운 자세가 정면
        XCTAssertEqual(d.session.phase, .mission)
        d.run(0.2, roll: 20)
        XCTAssertEqual(d.session.missionRoll, 0, accuracy: 0.5)
    }

    func test_모니터링_알림에_반응이_없으면_안내_중에_보정하지_않는다() {
        let d = Driver()
        d.reachAlert()
        d.run(10.1)
        XCTAssertEqual(d.session.phase, .gap)
        XCTAssertFalse(d.session.isCalibrating)
    }

    func test_쪽잠_뒤_모니터링에서_울린_알림에는_보정을_넣지_않는다() {
        let d = Driver()
        reachNapAlert(d)
        _ = d.session.dismissAlert(at: d.time)
        d.run(904, acceleration: 0.2)       // 보정 3초 + 15분을 움직이며 무사히 마친다
        XCTAssertEqual(d.session.phase, .monitoring)
        d.nod(4)
        _ = d.session.alarmSoundBegan(at: d.time)
        _ = d.session.dismissAlert(at: d.time)
        d.run(0.2)
        XCTAssertFalse(d.session.isCalibrating)
    }

    // MARK: 연결 끊김 / 중지

    func test_센서_값이_2초_넘게_끊기면_경고하고_다시_오면_지우고_보정한다() {
        let d = Driver()
        d.startMonitoring()
        d.run(2.2, sensor: false)
        XCTAssertTrue(d.session.airPodsDisconnected)
        XCTAssertEqual(d.take(), [.showDisconnectWarning])
        d.run(0.2)
        XCTAssertFalse(d.session.airPodsDisconnected)
        XCTAssertTrue(d.session.isCalibrating)
        XCTAssertEqual(d.take(), [.clearDisconnectWarning])
    }

    func test_해제_알림을_받으면_한_번만_경고하고_다시_연결되면_지운다() {
        let d = Driver()
        d.startMonitoring()
        XCTAssertEqual(d.session.connectionChanged(false, at: d.time), [.showDisconnectWarning])
        XCTAssertEqual(d.session.connectionChanged(false, at: d.time), [])
        XCTAssertEqual(d.session.connectionChanged(true, at: d.time), [.clearDisconnectWarning])
        XCTAssertFalse(d.session.airPodsDisconnected)
    }

    func test_추가_탐지_중_끊기면_미동과_15분이_멈추고_미션이_시작되지_않는다() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(100)
        d.run(2.2, sensor: false)           // 끊김으로 판단
        let still = d.session.stillSeconds
        let remaining = d.session.extraRemaining
        _ = d.take()
        d.run(1200, sensor: false)          // 미동 10분과 추가 탐지 15분을 훌쩍 넘긴다
        XCTAssertEqual(d.session.phase, .extraDetection)
        XCTAssertEqual(d.session.stillSeconds, still)
        XCTAssertEqual(d.session.extraRemaining, remaining, accuracy: 0.2)
        XCTAssertEqual(d.take(), [])
    }

    func test_미동_시간이_거의_찼을_때_빼도_미션이_시작되지_않는다() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(599)                          // 미동 10분에 1초 모자란다
        d.run(30, sensor: false)            // 뺀다
        XCTAssertEqual(d.session.phase, .extraDetection)
    }

    func test_추가_탐지_중_다시_연결하면_전부_초기화하고_보정_뒤_모니터링() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.dismissAlert(at: d.time)
        d.run(100)
        d.nod(2)
        d.run(5, sensor: false)
        d.run(0.2)                          // 다시 착용
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertEqual(d.session.nodCount, 0)
        XCTAssertEqual(d.session.stillSeconds, 0)
        XCTAssertTrue(d.session.isCalibrating)
    }

    func test_모니터링_중_다시_연결하면_꾸벅임_기록을_지운다() {
        let d = Driver()
        d.startMonitoring()
        d.nod(3)
        d.run(5, sensor: false)
        d.run(0.2)
        XCTAssertEqual(d.session.nodCount, 0)
        XCTAssertTrue(d.session.isCalibrating)
    }

    func test_연결_알림이_센서_값보다_먼저_와도_다시_끊김으로_보지_않는다() {
        let d = Driver()
        d.startMonitoring()
        d.run(5, sensor: false)
        _ = d.take()
        _ = d.session.connectionChanged(true, at: d.time)
        d.run(1, sensor: false)             // 첫 센서 값이 아직 안 왔다
        XCTAssertFalse(d.session.airPodsDisconnected)
        XCTAssertEqual(d.take(), [])
    }

    func test_알림을_울리기로_한_뒤_끊겼다_연결돼도_알림은_이어진다() {
        let d = Driver()
        d.startMonitoring()
        d.nod(4)                            // 알림음 시작 전
        _ = d.session.connectionChanged(false, at: d.time)
        _ = d.session.connectionChanged(true, at: d.time)
        _ = d.session.alarmSoundBegan(at: d.time)
        XCTAssertEqual(d.session.phase, .alert1)
        XCTAssertEqual(d.session.nodCount, 4)
    }

    // MARK: 알림·미션 중 끊김

    /// 알림을 두어 미션을 시작한다
    private func reachMission(_ d: Driver) {
        d.reachAlert()
        d.run(13.3)
        _ = d.take()
    }

    func test_알림과_3초_안내는_끊겨도_그대로_진행해_미션이_된다() {
        let d = Driver()
        d.reachAlert()
        d.run(10.1, sensor: false)
        XCTAssertEqual(d.session.phase, .gap)
        d.run(3.1, sensor: false)
        XCTAssertEqual(d.session.phase, .mission)
    }

    func test_미션_중_끊기면_건너뛰지_않고_기다린다() {
        let d = Driver()
        reachMission(d)
        d.run(1800, sensor: false)
        XCTAssertEqual(d.session.phase, .mission)
        XCTAssertEqual(d.take(), [.showDisconnectWarning, .startVibrating])
        XCTAssertEqual(d.session.dismissAlert(at: d.time), [])
        XCTAssertEqual(d.session.cancelNap(at: d.time), [])
        XCTAssertEqual(d.session.finishMission(at: d.time), [])
        XCTAssertEqual(d.session.phase, .mission)
    }

    func test_미션_중_다시_연결하면_3초_보정_뒤_처음부터() {
        let d = Driver()
        reachMission(d)
        d.run(3.3, roll: 28.6)                              // 1단계 통과
        XCTAssertEqual(d.session.missionStepIndex, 1)
        d.run(5, sensor: false)
        _ = d.take()
        d.run(0.1, roll: 20)                                // 다시 착용
        XCTAssertEqual(d.take(), [.clearDisconnectWarning, .playMissionMusic, .stopVibrating])
        XCTAssertEqual(d.session.missionStepIndex, 0)
        XCTAssertEqual(d.session.missionStepProgress, 0)
        XCTAssertTrue(d.session.isCalibrating)
        XCTAssertEqual(d.session.missionTargetRoll, 0)      // 보정 중에는 정면을 보여 준다
        d.run(3.1, roll: 20)                                // 20도 기운 자세가 새 정면
        XCTAssertFalse(d.session.isCalibrating)
        d.run(1, roll: 48.6)                                // 새 기준에서 오른쪽 28.6도
        XCTAssertEqual(d.session.missionStepProgress, 1, accuracy: 0.2)
    }

    func test_끊긴_채_시작한_미션도_연결하면_보정부터() {
        let d = Driver()
        d.reachAlert()
        d.run(14, sensor: false)
        XCTAssertEqual(d.session.phase, .mission)
        d.run(0.2)
        XCTAssertTrue(d.session.isCalibrating)
        XCTAssertEqual(d.session.missionStepIndex, 0)
    }

    func test_끊긴_채_알림을_끄면_기다렸다가_연결_뒤_모니터링() {
        let d = Driver()
        d.reachAlert()
        d.run(3, sensor: false)
        _ = d.session.dismissAlert(at: d.time)
        d.run(1200, sensor: false)
        XCTAssertEqual(d.session.phase, .extraDetection)    // 미션 없이 기다린다
        d.run(0.2)
        XCTAssertEqual(d.session.phase, .monitoring)
        XCTAssertTrue(d.session.isCalibrating)
    }

    // MARK: AirPods 없이 알림 (폰 스피커 대신 진동)

    func test_알림_중_빼면_진동하고_다시_끼면_AirPods에서_알림음() {
        let d = Driver()
        d.reachAlert()
        XCTAssertEqual(d.session.connectionChanged(false, at: d.time), [.showDisconnectWarning, .startVibrating])
        XCTAssertEqual(d.session.connectionChanged(true, at: d.time),
                       [.clearDisconnectWarning, .playAlertSound, .stopVibrating])
        XCTAssertEqual(d.session.phase, .alert1)
    }

    func test_뺀_채_미션까지_가면_음악_없이_진동이_이어진다() {
        let d = Driver()
        d.reachAlert()
        d.run(2.2, sensor: false)
        XCTAssertEqual(d.take(), [.showDisconnectWarning, .startVibrating])
        d.run(1800, sensor: false)
        XCTAssertEqual(d.session.phase, .mission)
        XCTAssertFalse(d.take().contains(where: { $0 == .playMissionMusic || $0 == .stopVibrating }))
        d.run(0.1)
        XCTAssertEqual(d.take(), [.clearDisconnectWarning, .playMissionMusic, .stopVibrating])
    }

    func test_AirPods_없이_쪽잠이_끝나면_소리_대신_진동으로_1차_알림() {
        let d = Driver()
        d.startMonitoring()
        _ = d.session.startNap(minutes: 1, alarmAuthorized: false, at: d.time)
        d.run(60.3, sensor: false)
        XCTAssertEqual(d.session.phase, .alert1)
        XCTAssertFalse(d.effects.contains(.ringAlarmNow))
        XCTAssertTrue(d.effects.contains(.startVibrating))
    }

    func test_뺀_채_알림을_끄면_진동이_멈춘다() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.connectionChanged(false, at: d.time)
        XCTAssertEqual(d.session.dismissAlert(at: d.time), [.stopAlarm, .stopVibrating])
    }

    func test_모니터링을_중지하면_진동이_멈춘다() {
        let d = Driver()
        d.reachAlert()
        _ = d.session.connectionChanged(false, at: d.time)
        XCTAssertTrue(d.session.stop().contains(.stopVibrating))
    }

    func test_모니터링_중에_빼는_것은_진동하지_않는다() {
        let d = Driver()
        d.startMonitoring()
        XCTAssertEqual(d.session.connectionChanged(false, at: d.time), [.showDisconnectWarning])
    }

    func test_시작_전에는_연결_변화를_무시한다() {
        let d = Driver()
        XCTAssertEqual(d.session.connectionChanged(false, at: d.time), [])
        XCTAssertFalse(d.session.airPodsDisconnected)
    }

    func test_중지하면_대기_상태() {
        let d = Driver()
        d.startMonitoring()
        d.nod(2)
        XCTAssertEqual(d.session.stop(), [.clearDisconnectWarning, .stopAlarm])
        XCTAssertEqual(d.session.phase, .idle)
        XCTAssertEqual(d.session.nodCount, 0)
    }
}
