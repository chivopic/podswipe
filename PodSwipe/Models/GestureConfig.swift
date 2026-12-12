import Foundation

enum RouteFilterMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case airPodsOnly
    case anyBluetooth
    case allOutputsDebug

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .airPodsOnly:
            return "仅 AirPods"
        case .anyBluetooth:
            return "任意蓝牙音频"
        case .allOutputsDebug:
            return "所有输出（调试）"
        }
    }

    var detailDescription: String {
        switch self {
        case .airPodsOnly:
            return "默认模式：仅连接 AirPods 时接管音量滑动"
        case .anyBluetooth:
            return "任意蓝牙耳机/音箱连接时接管"
        case .allOutputsDebug:
            return "外放、有线耳机与模拟器均接管，方便调试"
        }
    }
}

enum AccelerationPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case fixed15
    case fixed30
    case fine
    case standard
    case aggressive
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fixed15: return "固定步进 (每次 15s)"
        case .fixed30: return "固定步进 (每次 30s)"
        case .fine: return "精细加速 (10/20/45/90s)"
        case .standard: return "标准加速 (15/30/60/120s)"
        case .aggressive: return "大跨度加速 (15/45/90/180s)"
        case .custom: return "自定义"
        }
    }

    var steps: [TimeInterval]? {
        switch self {
        case .fixed15: return [15]
        case .fixed30: return [30]
        case .fine: return [10, 20, 45, 90]
        case .standard: return [15, 30, 60, 120]
        case .aggressive: return [15, 45, 90, 180]
        case .custom: return nil
        }
    }
}

struct GestureConfig: Codable, Equatable, Sendable {
    /// Default safe volume clamping band: [20%, 80%], cleanly aligned with AirPods Pro 3's 5% step.
    static let defaultMinSafeVolume: Float = 0.20
    static let defaultMaxSafeVolume: Float = 0.80

    var accelerationSteps: [TimeInterval]
    var accelerationWindow: TimeInterval
    var reboundSuppressionWindow: TimeInterval
    var reboundTimeout: TimeInterval
    var minVolumeDelta: Float
    var minSafeVolume: Float
    var maxSafeVolume: Float

    init(
        accelerationSteps: [TimeInterval] = [15],
        accelerationWindow: TimeInterval = 1.8,
        reboundSuppressionWindow: TimeInterval = 0.25,
        reboundTimeout: TimeInterval = 0.70,
        minVolumeDelta: Float = 0.015,
        minSafeVolume: Float = GestureConfig.defaultMinSafeVolume,
        maxSafeVolume: Float = GestureConfig.defaultMaxSafeVolume
    ) {
        self.accelerationSteps = accelerationSteps.isEmpty ? [15] : accelerationSteps
        self.accelerationWindow = max(0.3, accelerationWindow)
        self.reboundSuppressionWindow = max(0.05, reboundSuppressionWindow)
        self.reboundTimeout = max(reboundSuppressionWindow + 0.1, reboundTimeout)
        self.minVolumeDelta = max(0.005, minVolumeDelta)
        self.minSafeVolume = min(max(0.0625, minSafeVolume), 0.4375)
        self.maxSafeVolume = min(max(0.5625, maxSafeVolume), 0.9375)
    }

    func clampedBaseline(_ volume: Float) -> Float {
        min(max(volume, minSafeVolume), maxSafeVolume)
    }
}
