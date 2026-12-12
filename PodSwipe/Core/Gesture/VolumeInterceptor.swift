import AVFoundation
import Foundation
import MediaPlayer
import Observation
import UIKit

@MainActor
@Observable
final class VolumeInterceptor {
    private(set) var isActive: Bool = false
    private(set) var currentVolume: Float = AVAudioSession.sharedInstance().outputVolume
    private(set) var baselineVolume: Float = 0.5
    private(set) var isRebounding: Bool = false
    private(set) var lastAction: SwipeSeekAction?
    private(set) var streakCount: Int = 0
    private(set) var isVolumeViewMounted: Bool = false
    private(set) var volumeSamples: [VolumeSample] = []

    var onSeekAction: ((SwipeSeekAction) -> Void)?
    var onDiagnosticLog: ((DiagnosticLogEntry.Category, String) -> Void)?

    @ObservationIgnored private var stateMachine: SwipeGestureStateMachine
    @ObservationIgnored private nonisolated(unsafe) var volumeObservation: NSKeyValueObservation?
    @ObservationIgnored private var volumeView: MPVolumeView?
    @ObservationIgnored private nonisolated(unsafe) var reboundApplyTask: Task<Void, Never>?
    @ObservationIgnored private nonisolated(unsafe) var reboundTimeoutTask: Task<Void, Never>?

    private let maxSamples = 90

    init(config: GestureConfig = GestureConfig()) {
        self.stateMachine = SwipeGestureStateMachine(config: config)
        self.currentVolume = AVAudioSession.sharedInstance().outputVolume
        self.baselineVolume = config.clampedBaseline(currentVolume)
        startObservingSystemVolume()
    }

    deinit {
        volumeObservation?.invalidate()
        reboundApplyTask?.cancel()
        reboundTimeoutTask?.cancel()
    }

    func updateConfig(_ config: GestureConfig) {
        stateMachine.updateConfig(config)
    }

    func attachVolumeViewIfNeeded() {
        if let existing = volumeView, existing.superview != nil {
            isVolumeViewMounted = true
            return
        }

        guard let window = activeKeyWindow() else {
            isVolumeViewMounted = false
            return
        }

        let view = volumeView ?? createHiddenVolumeView()
        if view.superview !== window {
            view.removeFromSuperview()
            window.addSubview(view)
        }
        volumeView = view
        isVolumeViewMounted = true
        onDiagnosticLog?(.volume, "隐藏 MPVolumeView 已持久挂载至主窗口")
    }

    func activate() {
        attachVolumeViewIfNeeded()
        let systemVol = AVAudioSession.sharedInstance().outputVolume
        currentVolume = systemVol
        let now = ProcessInfo.processInfo.systemUptime
        let outcome = stateMachine.activate(currentVolume: systemVol, now: now)
        syncPublishedState()

        switch outcome {
        case .ready(let baseline):
            recordSample(volume: systemVol, baseline: baseline, suppressed: false)
            onDiagnosticLog?(.gesture, String(format: "已激活控进度，基准音量 %.3f", baseline))
        case .needsRebound(let target, let original):
            recordSample(volume: original, baseline: target, suppressed: true)
            onDiagnosticLog?(.gesture, String(format: "音量 %.3f 超出安全区，自动钳位至 %.3f", original, target))
            applySystemVolumeRebound(to: target)
        }
    }

    func deactivate(reason: String? = nil) {
        guard isActive || stateMachine.isActive else { return }
        reboundApplyTask?.cancel()
        reboundTimeoutTask?.cancel()
        stateMachine.deactivate()
        syncPublishedState()
        if let reason {
            onDiagnosticLog?(.gesture, "已解除控进度（\(reason)）")
        }
    }

    /// Simulates a swipe gesture for iOS Simulator or quick diagnostics testing.
    func simulateSwipe(direction: SwipeDirection) {
        if !isActive {
            activate()
        }
        let step: Float = direction == .forward ? 0.0625 : -0.0625
        let syntheticVolume = min(max(stateMachine.baselineVolume + step, 0.0), 1.0)
        handleObservedVolume(syntheticVolume, isSimulated: true)

        // Simulate MPVolumeView rebounding back to baseline shortly after.
        let target = stateMachine.baselineVolume
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(70))
            guard let self, self.isActive else { return }
            self.handleObservedVolume(target, isSimulated: true)
        }
    }

    /// Simulates hitting 0% or 100% system volume before activating to verify clamping.
    func simulateBoundaryActivation(edgeVolume: Float) {
        let now = ProcessInfo.processInfo.systemUptime
        let outcome = stateMachine.activate(currentVolume: edgeVolume, now: now)
        currentVolume = edgeVolume
        syncPublishedState()

        switch outcome {
        case .ready(let baseline):
            recordSample(volume: edgeVolume, baseline: baseline, suppressed: false)
        case .needsRebound(let target, let original):
            recordSample(volume: original, baseline: target, suppressed: true)
            onDiagnosticLog?(.volume, String(format: "模拟边界 %.0f%% -> 钳位至 %.1f%%", original * 100, target * 100))
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(80))
                guard let self, self.isActive else { return }
                self.handleObservedVolume(target, isSimulated: true)
            }
        }
    }

    private func startObservingSystemVolume() {
        let session = AVAudioSession.sharedInstance()
        volumeObservation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let newVolume = change.newValue else { return }
            Task { @MainActor [weak self] in
                self?.handleObservedVolume(newVolume, isSimulated: false)
            }
        }
    }

    private func handleObservedVolume(_ newVolume: Float, isSimulated: Bool) {
        currentVolume = newVolume
        let now = ProcessInfo.processInfo.systemUptime
        let event = stateMachine.processVolumeChange(newVolume: newVolume, now: now)
        syncPublishedState()

        switch event {
        case .seek(let action):
            lastAction = action
            recordSample(volume: newVolume, baseline: action.reboundTarget, suppressed: false)
            let prefix = isSimulated ? "[模拟] " : ""
            onDiagnosticLog?(
                .gesture,
                String(
                    format: "%@%@ %@（第%d档，连滑%d次，音量 %.3f -> 回弹 %.3f）",
                    prefix,
                    action.direction.displayName,
                    action.formattedDelta,
                    action.tierNumber,
                    action.streakCount,
                    newVolume,
                    action.reboundTarget
                )
            )
            if !isSimulated {
                applySystemVolumeRebound(to: action.reboundTarget)
            }
            onSeekAction?(action)

        case .ignored(let reason):
            switch reason {
            case .inactive:
                recordSample(volume: newVolume, baseline: newVolume, suppressed: false)
            case .belowThreshold:
                recordSample(volume: newVolume, baseline: stateMachine.baselineVolume, suppressed: true)
            case .reboundSuppressed(_, let target):
                recordSample(volume: newVolume, baseline: target, suppressed: true)
            case .reboundCompleted(let target):
                reboundApplyTask?.cancel()
                reboundTimeoutTask?.cancel()
                recordSample(volume: newVolume, baseline: target, suppressed: true)
                onDiagnosticLog?(.volume, String(format: "回弹到位 %.3f，解除抑制", target))
            case .reboundTimedOut(let adopted):
                reboundApplyTask?.cancel()
                reboundTimeoutTask?.cancel()
                recordSample(volume: newVolume, baseline: adopted, suppressed: true)
                onDiagnosticLog?(.volume, String(format: "回弹超时降级，收敛新基准 %.3f", adopted))
            }
        }
    }

    private func applySystemVolumeRebound(to target: Float) {
        attachVolumeViewIfNeeded()
        reboundApplyTask?.cancel()
        reboundTimeoutTask?.cancel()

        // Wait ~40ms so MPVolumeView's internal UISlider catches up to the new hardware volume first;
        // otherwise calling setValue(target) while slider.value == target is a UIKit no-op.
        reboundApplyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard let self, !Task.isCancelled, self.stateMachine.isRebounding else { return }
            self.writeSliderVolume(target)

            // Retry once at +180ms if system outputVolume still hasn't moved back to target.
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, self.stateMachine.isRebounding else { return }
            let liveVol = AVAudioSession.sharedInstance().outputVolume
            if abs(liveVol - target) > 0.02 {
                self.writeSliderVolume(target)
            }
        }

        let timeoutMs = Int((stateMachine.config.reboundTimeout + 0.05) * 1000)
        reboundTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(timeoutMs))
            guard let self, !Task.isCancelled else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let liveVol = AVAudioSession.sharedInstance().outputVolume
            if let adopted = self.stateMachine.handleReboundTimeoutIfNeeded(now: now, currentVolume: liveVol) {
                self.syncPublishedState()
                self.onDiagnosticLog?(.volume, String(format: "定时器兜底：回弹超时，基准更新为 %.3f", adopted))
            }
        }
    }

    private func writeSliderVolume(_ target: Float) {
        guard let slider = findVolumeSlider() else {
            onDiagnosticLog?(.volume, "未找到 MPVolumeView 内部滑块，等待超时降级")
            return
        }
        // If UIKit's slider hasn't updated its cached value away from target yet, nudge slightly first.
        if abs(slider.value - target) < 0.002 {
            let nudge = min(max(target + 0.005, 0.0), 1.0)
            slider.setValue(nudge, animated: false)
        }
        slider.setValue(target, animated: false)
        slider.sendActions(for: .touchUpInside)
    }

    private func syncPublishedState() {
        isActive = stateMachine.isActive
        baselineVolume = stateMachine.baselineVolume
        isRebounding = stateMachine.isRebounding
        streakCount = stateMachine.streakCount
    }

    private func recordSample(volume: Float, baseline: Float, suppressed: Bool) {
        let sample = VolumeSample(
            timestamp: Date(),
            volume: volume,
            baseline: baseline,
            isSuppressed: suppressed
        )
        volumeSamples.append(sample)
        if volumeSamples.count > maxSamples {
            volumeSamples.removeFirst(volumeSamples.count - maxSamples)
        }
    }

    private func createHiddenVolumeView() -> MPVolumeView {
        // Must remain alpha > 0 and isHidden == false so iOS continues honoring background slider updates.
        let view = MPVolumeView(frame: CGRect(x: -120, y: -120, width: 44, height: 44))
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.isHidden = false
        return view
    }

    private func findVolumeSlider() -> UISlider? {
        guard let volumeView else { return nil }
        for subview in volumeView.subviews {
            if let slider = subview as? UISlider {
                return slider
            }
        }
        return nil
    }

    private func activeKeyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let key = scene.windows.first(where: { $0.isKeyWindow }) {
                return key
            }
        }
        return scenes.first?.windows.first
    }
}
