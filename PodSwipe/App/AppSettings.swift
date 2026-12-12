import Foundation
import Observation
import SwiftUI

enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    private enum Keys {
        static let isSwipeSeekEnabled = "podswipe.isSwipeSeekEnabled"
        static let unlockVolumeWhenPaused = "podswipe.unlockVolumeWhenPaused"
        static let soundFeedbackEnabled = "podswipe.soundFeedbackEnabled"
        static let routeFilterMode = "podswipe.routeFilterMode"
        static let preset = "podswipe.preset.v2"
        static let customSteps = "podswipe.customSteps.v2"
        static let accelerationWindow = "podswipe.accelerationWindow"
        static let reboundSuppressionWindow = "podswipe.reboundSuppressionWindow"
        static let softwareVolume = "podswipe.softwareVolume"
        static let playbackRate = "podswipe.playbackRate"
        static let appearance = "podswipe.appearance"
    }

    private let defaults: UserDefaults

    var isSwipeSeekEnabled: Bool {
        didSet { defaults.set(isSwipeSeekEnabled, forKey: Keys.isSwipeSeekEnabled) }
    }

    var unlockVolumeWhenPaused: Bool {
        didSet { defaults.set(unlockVolumeWhenPaused, forKey: Keys.unlockVolumeWhenPaused) }
    }

    var soundFeedbackEnabled: Bool {
        didSet { defaults.set(soundFeedbackEnabled, forKey: Keys.soundFeedbackEnabled) }
    }

    var routeFilterMode: RouteFilterMode {
        didSet { defaults.set(routeFilterMode.rawValue, forKey: Keys.routeFilterMode) }
    }

    var preset: AccelerationPreset {
        didSet {
            defaults.set(preset.rawValue, forKey: Keys.preset)
            if let presetSteps = preset.steps {
                customSteps = presetSteps
            }
        }
    }

    var customSteps: [TimeInterval] {
        didSet { defaults.set(customSteps, forKey: Keys.customSteps) }
    }

    var accelerationWindow: TimeInterval {
        didSet { defaults.set(accelerationWindow, forKey: Keys.accelerationWindow) }
    }

    var reboundSuppressionWindow: TimeInterval {
        didSet { defaults.set(reboundSuppressionWindow, forKey: Keys.reboundSuppressionWindow) }
    }

    var softwareVolume: Float {
        didSet { defaults.set(softwareVolume, forKey: Keys.softwareVolume) }
    }

    var playbackRate: Float {
        didSet { defaults.set(playbackRate, forKey: Keys.playbackRate) }
    }

    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    var gestureConfig: GestureConfig {
        GestureConfig(
            accelerationSteps: customSteps,
            accelerationWindow: accelerationWindow,
            reboundSuppressionWindow: reboundSuppressionWindow
        )
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isSwipeSeekEnabled = defaults.object(forKey: Keys.isSwipeSeekEnabled) as? Bool ?? true
        self.unlockVolumeWhenPaused = defaults.object(forKey: Keys.unlockVolumeWhenPaused) as? Bool ?? true
        self.soundFeedbackEnabled = defaults.object(forKey: Keys.soundFeedbackEnabled) as? Bool ?? true

        if let rawRoute = defaults.string(forKey: Keys.routeFilterMode),
           let parsedRoute = RouteFilterMode(rawValue: rawRoute) {
            self.routeFilterMode = parsedRoute
        } else {
            self.routeFilterMode = .airPodsOnly
        }

        if let rawPreset = defaults.string(forKey: Keys.preset),
           let parsedPreset = AccelerationPreset(rawValue: rawPreset) {
            self.preset = parsedPreset
        } else {
            self.preset = .fixed15
        }

        if let savedSteps = defaults.array(forKey: Keys.customSteps) as? [Double], !savedSteps.isEmpty {
            self.customSteps = savedSteps
        } else {
            self.customSteps = [15]
        }

        let savedAccel = defaults.double(forKey: Keys.accelerationWindow)
        self.accelerationWindow = savedAccel > 0 ? savedAccel : 1.8

        let savedSuppression = defaults.double(forKey: Keys.reboundSuppressionWindow)
        self.reboundSuppressionWindow = savedSuppression > 0 ? savedSuppression : 0.25

        if let savedSoftVol = defaults.object(forKey: Keys.softwareVolume) as? Float {
            self.softwareVolume = min(max(savedSoftVol, 0), 1)
        } else {
            self.softwareVolume = 1.0
        }

        let savedRate = defaults.float(forKey: Keys.playbackRate)
        self.playbackRate = (0.5...3.0).contains(savedRate) ? savedRate : 1.0

        if let rawAppearance = defaults.string(forKey: Keys.appearance),
           let parsedAppearance = AppAppearance(rawValue: rawAppearance) {
            self.appearance = parsedAppearance
        } else {
            self.appearance = .system
        }
    }
}
