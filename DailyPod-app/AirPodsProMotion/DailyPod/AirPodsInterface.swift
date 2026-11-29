//
//  AirPodsInterface.swift
//  AirPodsProMotion
//
//  보고서의 <<boundary>> AirPodsInterface + <<entity>> SensorData.
//  AirPods Pro 연결 여부를 확인하고 머리 모션 값을 받아 스토어에 넘긴다.
//

import Foundation
import CoreMotion
import Observation

/// AirPods에서 받은 한 번의 모션 측정값 (각도는 degree)
struct SensorData {
    let pitch: Double
    let roll: Double
    let yaw: Double
    /// 사용자 가속도 크기 (g)
    let acceleration: Double
    let timestamp: Date
}

@MainActor
@Observable
final class AirPodsInterface: NSObject, CMHeadphoneMotionManagerDelegate {
    private(set) var isConnected = false {
        didSet { if oldValue != isConnected { onConnectionChange?(isConnected) } }
    }

    /// 연결 상태가 바뀔 때 호출 (true = 연결됨)
    @ObservationIgnored var onConnectionChange: ((Bool) -> Void)?

    @ObservationIgnored private let manager = CMHeadphoneMotionManager()
    @ObservationIgnored private var onData: ((SensorData) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    var isSensorAvailable: Bool { manager.isDeviceMotionAvailable }

    /// 센서 수신 시작. 이미 수신 중이면 핸들러만 교체한다.
    func start(_ handler: @escaping (SensorData) -> Void) {
        onData = handler
        guard !manager.isDeviceMotionActive else { return }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            MainActor.assumeIsolated { self?.receive(motion) }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        onData = nil
    }

    private func receive(_ motion: CMDeviceMotion) {
        isConnected = true
        let a = motion.userAcceleration
        let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
        onData?(SensorData(
            pitch: motion.attitude.pitch * 180 / .pi,
            roll: motion.attitude.roll * 180 / .pi,
            yaw: motion.attitude.yaw * 180 / .pi,
            acceleration: magnitude,
            timestamp: Date()
        ))
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor in self.isConnected = true }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor in self.isConnected = false }
    }
}
