//
//  DailyPodTheme.swift
//  AirPodsProMotion
//
//  DailyPod 디자인 토큰과 공통 컴포넌트.
//  원칙: 순흑 배경, 시스템 글꼴, 얇은 선, 색은 상태를 알릴 때만 쓴다.
//

import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum DP {
    // 바탕과 면
    static let background = Color.black
    static let surface = Color(hex: 0x1C1C1E)
    static let surfaceRaised = Color(hex: 0x2C2C2E)
    static let divider = Color(hex: 0x38383A)

    // 글자
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: 0x8E8E93)
    static let textTertiary = Color(hex: 0x636366)

    // 색은 의미가 있을 때만
    static let accent = Color(hex: 0x0A84FF)
    static let accentDeep = Color(hex: 0x0A84FF)
    static let success = Color(hex: 0x30D158)
    static let successBg = Color(hex: 0x30D158).opacity(0.15)
    static let warning = Color(hex: 0xFF9F0A)
    static let warningBg = Color(hex: 0xFF9F0A).opacity(0.15)
    static let danger = Color(hex: 0xFF453A)

    // 1차 알림
    static let alertRed = Color(hex: 0xD92D20)
    static let alertGap = Color(hex: 0xC2410C)

    // 스트레칭 미션
    static let missionBg = Color(hex: 0x120D08)
    static let missionSurface = Color(hex: 0x1F1911)
    static let missionText = Color(hex: 0xF6F1E8)
    static let missionMuted = Color(hex: 0xA89A85)
    static let missionAccent = Color(hex: 0xFFB347)
    static let missionHead = Color(hex: 0xE9DCC6)

    static let sideMargin: CGFloat = 20
}

extension Font {
    /// 큰 숫자용: 시스템 글꼴, 자릿수 고정폭
    static func dpMono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }

    static func dpRounded(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - 버튼

/// 흰 바탕에 검은 글자. 화면마다 이 버튼은 하나만 둔다
struct PrimaryButtonStyle: ButtonStyle {
    var foreground: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var foreground: Color = DP.textPrimary
    var background: Color = DP.surfaceRaised

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - 카드

struct CardModifier: ViewModifier {
    var fill: Color = DP.surface
    var radius: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func dpCard(fill: Color = DP.surface, radius: CGFloat = 16) -> some View {
        modifier(CardModifier(fill: fill, radius: radius))
    }
}

/// 설정 앱처럼 한 줄씩 나열하는 목록 (줄 사이에 얇은 구분선)
struct DPList<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(DP.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct DPRow: View {
    var title: String
    var detail: String? = nil
    var symbol: String
    var tint: Color = DP.textSecondary
    var last = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(tint).frame(width: 26)
                Text(title).font(.system(size: 17)).foregroundStyle(DP.textPrimary)
                Spacer()
                if let detail { Text(detail).font(.system(size: 15)).foregroundStyle(DP.textSecondary) }
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            if !last { Rectangle().fill(DP.divider).frame(height: 0.5).padding(.leading, 56) }
        }
    }
}

// MARK: - 진행 링 / 바

struct ProgressRing<Content: View>: View {
    var progress: Double
    var lineWidth: CGFloat = 6
    var track: Color = DP.surfaceRaised
    var color: Color = .white
    var accessibilityLabel: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(Int(max(0, min(1, progress)) * 100))%")
    }
}

struct ProgressBar: View {
    var progress: Double
    var height: CGFloat = 4
    var track: Color = DP.surfaceRaised
    var color: Color = .white

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(color)
                    .frame(width: geo.size.width * max(0, min(1, progress)))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(max(0, min(1, progress)) * 100))%")
    }
}

// MARK: - 배경

/// 화면 상태별 단색 배경. 그라디언트나 빛 번짐은 쓰지 않는다
struct DPBackground: View {
    enum Style { case night, alert, gap, mission, success }
    var style: Style = .night

    private var color: Color {
        switch style {
        case .night, .success: DP.background
        case .alert: DP.alertRed
        case .gap: DP.alertGap
        case .mission: DP.missionBg
        }
    }

    var body: some View { color.ignoresSafeArea() }
}

/// 꾸벅임 횟수를 칸으로 나눈 원형 게이지
struct SegmentedRing: View {
    var count: Int
    var total: Int
    var color: Color
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            ForEach(0..<total, id: \.self) { i in
                let gap = 0.02
                let start = Double(i) / Double(total) + gap / 2
                let end = Double(i + 1) / Double(total) - gap / 2
                Circle()
                    .trim(from: start, to: end)
                    .stroke(i < count ? color : DP.surfaceRaised,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.easeOut(duration: 0.3), value: count)
    }
}

func formatClock(_ seconds: TimeInterval, hours: Bool = false) -> String {
    let s = max(0, Int(seconds.rounded(.down)))
    if hours {
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%02d:%02d", s / 60, s % 60)
}
