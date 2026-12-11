import Foundation

enum SwipeDirection: String, Codable, Equatable, Sendable {
    case forward
    case backward

    var symbol: String {
        switch self {
        case .forward: return "+"
        case .backward: return "-"
        }
    }

    var displayName: String {
        switch self {
        case .forward: return "快进"
        case .backward: return "快退"
        }
    }
}

struct SwipeSeekAction: Equatable, Sendable {
    let direction: SwipeDirection
    let deltaSeconds: TimeInterval
    /// 0-based tier index into `GestureConfig.accelerationSteps`
    let tierIndex: Int
    /// Consecutive swipe count in the same direction (1-based)
    let streakCount: Int
    /// Baseline volume that `MPVolumeView` should rebound to
    let reboundTarget: Float

    var tierNumber: Int { tierIndex + 1 }

    var formattedDelta: String {
        let seconds = Int(abs(deltaSeconds).rounded())
        return "\(direction.symbol)\(seconds)s"
    }
}

enum SwipeIgnoreReason: Equatable, Sendable {
    case inactive
    case belowThreshold(delta: Float)
    case reboundSuppressed(current: Float, target: Float)
    case reboundCompleted(target: Float)
    case reboundTimedOut(adoptedVolume: Float)
}

enum SwipeEvent: Equatable, Sendable {
    case seek(SwipeSeekAction)
    case ignored(SwipeIgnoreReason)
}

enum ActivationOutcome: Equatable, Sendable {
    case ready(baseline: Float)
    case needsRebound(target: Float, originalVolume: Float)
}

struct SwipeGestureStateMachine: Sendable {
    private(set) var config: GestureConfig
    private(set) var isActive: Bool = false
    private(set) var baselineVolume: Float = 0.5
    private(set) var pendingReboundTarget: Float?
    private(set) var reboundStartedAt: TimeInterval?
    private(set) var reboundSuppressedUntil: TimeInterval?
    private(set) var lastObservedVolume: Float = 0.5
    private(set) var lastDirection: SwipeDirection?
    private(set) var streakCount: Int = 0
    private(set) var lastGestureAt: TimeInterval?

    private static let arrivalTolerance: Float = 0.012
    private static let clampReboundThreshold: Float = 0.005

    init(config: GestureConfig = GestureConfig()) {
        self.config = config
    }

    var isRebounding: Bool {
        pendingReboundTarget != nil
    }

    mutating func updateConfig(_ newConfig: GestureConfig) {
        self.config = newConfig
    }

    @discardableResult
    mutating func activate(currentVolume: Float, now: TimeInterval) -> ActivationOutcome {
        let clamped = config.clampedBaseline(currentVolume)
        isActive = true
        baselineVolume = clamped
        lastObservedVolume = currentVolume
        lastDirection = nil
        streakCount = 0
        lastGestureAt = nil

        if abs(clamped - currentVolume) > Self.clampReboundThreshold {
            beginRebound(to: clamped, now: now)
            return .needsRebound(target: clamped, originalVolume: currentVolume)
        } else {
            clearRebound()
            return .ready(baseline: clamped)
        }
    }

    mutating func deactivate() {
        isActive = false
        clearRebound()
        lastDirection = nil
        streakCount = 0
        lastGestureAt = nil
    }

    mutating func processVolumeChange(newVolume: Float, now: TimeInterval) -> SwipeEvent {
        let previousVolume = lastObservedVolume
        lastObservedVolume = newVolume

        guard isActive else {
            return .ignored(.inactive)
        }

        if let target = pendingReboundTarget,
           let startedAt = reboundStartedAt,
           let suppressedUntil = reboundSuppressedUntil {
            if abs(newVolume - target) <= Self.arrivalTolerance {
                clearRebound()
                return .ignored(.reboundCompleted(target: target))
            }

            if now < suppressedUntil {
                return .ignored(.reboundSuppressed(current: newVolume, target: target))
            }

            if (now - startedAt) >= config.reboundTimeout {
                clearRebound()
                baselineVolume = config.clampedBaseline(newVolume)
                return .ignored(.reboundTimedOut(adoptedVolume: baselineVolume))
            }

            // Between suppression window and timeout:
            // If volume is still stepping toward target, suppress intermediate KVO step.
            let wasDistance = abs(previousVolume - target)
            let nowDistance = abs(newVolume - target)
            if nowDistance < wasDistance - 0.002 {
                return .ignored(.reboundSuppressed(current: newVolume, target: target))
            }

            // Otherwise user initiated a new swipe right after the suppression window.
            clearRebound()
        }

        let delta = newVolume - baselineVolume
        guard abs(delta) >= config.minVolumeDelta else {
            return .ignored(.belowThreshold(delta: delta))
        }

        let direction: SwipeDirection = delta > 0 ? .forward : .backward

        // Consecutive same-direction swipe within acceleration window escalates tier.
        // Opposite direction immediately resets to tier 1 (fine adjustment).
        if lastDirection == direction,
           let previousGestureTime = lastGestureAt,
           (now - previousGestureTime) <= config.accelerationWindow {
            streakCount += 1
        } else {
            streakCount = 1
        }

        lastDirection = direction
        lastGestureAt = now

        let tierIndex = min(streakCount - 1, config.accelerationSteps.count - 1)
        let stepSeconds = config.accelerationSteps[tierIndex]
        let signedDelta = direction == .forward ? stepSeconds : -stepSeconds

        beginRebound(to: baselineVolume, now: now)

        let action = SwipeSeekAction(
            direction: direction,
            deltaSeconds: signedDelta,
            tierIndex: tierIndex,
            streakCount: streakCount,
            reboundTarget: baselineVolume
        )
        return .seek(action)
    }

    @discardableResult
    mutating func handleReboundTimeoutIfNeeded(now: TimeInterval, currentVolume: Float) -> Float? {
        guard isActive,
              pendingReboundTarget != nil,
              let startedAt = reboundStartedAt,
              (now - startedAt) >= config.reboundTimeout else {
            return nil
        }
        clearRebound()
        let adopted = config.clampedBaseline(currentVolume)
        baselineVolume = adopted
        lastObservedVolume = currentVolume
        return adopted
    }

    private mutating func beginRebound(to target: Float, now: TimeInterval) {
        pendingReboundTarget = target
        reboundStartedAt = now
        reboundSuppressedUntil = now + config.reboundSuppressionWindow
    }

    private mutating func clearRebound() {
        pendingReboundTarget = nil
        reboundStartedAt = nil
        reboundSuppressedUntil = nil
    }
}
