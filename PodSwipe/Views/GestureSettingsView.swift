import SwiftUI

struct GestureSettingsView: View {
    @Bindable var playerManager: PodcastPlayerManager

    var body: some View {
        NavigationStack {
            Form {
                Section("外观") {
                    Picker(
                        "主题模式",
                        selection: Binding(
                            get: { playerManager.settings.appearance },
                            set: { playerManager.settings.appearance = $0 }
                        )
                    ) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("核心开关") {
                    Toggle(
                        "启用滑动控进度",
                        isOn: Binding(
                            get: { playerManager.settings.isSwipeSeekEnabled },
                            set: {
                                playerManager.settings.isSwipeSeekEnabled = $0
                                playerManager.syncSettings()
                            }
                        )
                    )

                    Toggle(
                        "暂停时自动解锁系统音量",
                        isOn: Binding(
                            get: { playerManager.settings.unlockVolumeWhenPaused },
                            set: {
                                playerManager.settings.unlockVolumeWhenPaused = $0
                                playerManager.syncSettings()
                            }
                        )
                    )

                    Text("开启后：播放时滑动耳机柄控进度；单击耳机柄暂停后即可正常调节系统音量，恢复播放时自动将新音量钳位为基准值。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("蓝牙路由过滤") {
                    Picker(
                        "生效设备",
                        selection: Binding(
                            get: { playerManager.settings.routeFilterMode },
                            set: {
                                playerManager.settings.routeFilterMode = $0
                                playerManager.syncSettings()
                            }
                        )
                    ) {
                        ForEach(RouteFilterMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Text(playerManager.settings.routeFilterMode.detailDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("连续滑动加速档位") {
                    Picker(
                        "预设档位",
                        selection: Binding(
                            get: { playerManager.settings.preset },
                            set: {
                                playerManager.settings.preset = $0
                                playerManager.syncSettings()
                            }
                        )
                    ) {
                        ForEach(AccelerationPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }

                    ForEach(0..<playerManager.settings.customSteps.count, id: \.self) { idx in
                        Stepper(
                            value: Binding(
                                get: { Int(playerManager.settings.customSteps[idx]) },
                                set: { newVal in
                                    var updated = playerManager.settings.customSteps
                                    updated[idx] = TimeInterval(newVal)
                                    playerManager.settings.customSteps = updated
                                    playerManager.settings.preset = .custom
                                    playerManager.syncSettings()
                                }
                            ),
                            in: 5...300,
                            step: 5
                        ) {
                            Text("第 \(idx + 1) 档：\(Int(playerManager.settings.customSteps[idx])) 秒")
                                .monospacedDigit()
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("连续加速时间窗")
                            Spacer()
                            Text(String(format: "%.1f 秒", playerManager.settings.accelerationWindow))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { playerManager.settings.accelerationWindow },
                                set: {
                                    playerManager.settings.accelerationWindow = $0
                                    playerManager.syncSettings()
                                }
                            ),
                            in: 0.6...3.5,
                            step: 0.1
                        )
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("回弹抑制窗（防自触发）")
                            Spacer()
                            Text("\(Int((playerManager.settings.reboundSuppressionWindow * 1000).rounded())) ms")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { playerManager.settings.reboundSuppressionWindow },
                                set: {
                                    playerManager.settings.reboundSuppressionWindow = $0
                                    playerManager.syncSettings()
                                }
                            ),
                            in: 0.12...0.50,
                            step: 0.01
                        )
                    }
                }

                Section("盲操提示音") {
                    Toggle(
                        "启用提示音反馈",
                        isOn: Binding(
                            get: { playerManager.settings.soundFeedbackEnabled },
                            set: { playerManager.settings.soundFeedbackEnabled = $0 }
                        )
                    )

                    HStack(spacing: 12) {
                        Button("试听上滑（升调）") {
                            playerManager.previewFeedbackSound(direction: .forward, tierIndex: 0)
                        }
                        .buttonStyle(.bordered)

                        Button("试听下滑（降调）") {
                            playerManager.previewFeedbackSound(direction: .backward, tierIndex: 0)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("手势设置")
        }
    }
}
