import SwiftUI
import UIKit

struct DiagnosticsView: View {
    @Bindable var playerManager: PodcastPlayerManager

    var body: some View {
        NavigationStack {
            List {
                Section("实时音量曲线与安全区间") {
                    VolumeWaveformChart(
                        samples: playerManager.volumeInterceptor.volumeSamples,
                        baseline: playerManager.volumeInterceptor.baselineVolume,
                        minSafe: GestureConfig.defaultMinSafeVolume,
                        maxSafe: GestureConfig.defaultMaxSafeVolume
                    )
                    .frame(height: 170)
                    .padding(.vertical, 6)

                    HStack {
                        metricBadge(
                            title: "当前系统音量",
                            value: String(format: "%.1f%%", playerManager.volumeInterceptor.currentVolume * 100)
                        )
                        Spacer()
                        metricBadge(
                            title: "基准线",
                            value: String(format: "%.1f%%", playerManager.volumeInterceptor.baselineVolume * 100)
                        )
                        Spacer()
                        metricBadge(
                            title: "连滑计数",
                            value: "\(playerManager.volumeInterceptor.streakCount)"
                        )
                    }
                }

                Section("拦截与路由状态") {
                    LabeledContent("控进度状态", value: playerManager.interceptionStatus.badgeText)
                    LabeledContent("输出设备", value: playerManager.routeMonitor.outputName)
                    LabeledContent("端口类型", value: playerManager.routeMonitor.outputPortType)
                    LabeledContent("AirPods 已连接", value: playerManager.routeMonitor.isAirPodsConnected ? "是" : "否")
                    LabeledContent("MPVolumeView 挂载", value: playerManager.volumeInterceptor.isVolumeViewMounted ? "已挂载" : "未挂载")
                    LabeledContent("回弹抑制中", value: playerManager.volumeInterceptor.isRebounding ? "是" : "否")
                }

                Section("模拟器 / 真机调试触发") {
                    HStack(spacing: 10) {
                        Button {
                            playerManager.volumeInterceptor.simulateSwipe(direction: .backward)
                        } label: {
                            Label("模拟下滑", systemImage: "arrow.down.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            playerManager.volumeInterceptor.simulateSwipe(direction: .forward)
                        } label: {
                            Label("模拟上滑", systemImage: "arrow.up.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    HStack(spacing: 10) {
                        Button("模拟 0% 边界钳位") {
                            playerManager.volumeInterceptor.simulateBoundaryActivation(edgeVolume: 0.0)
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)

                        Button("模拟 100% 边界钳位") {
                            playerManager.volumeInterceptor.simulateBoundaryActivation(edgeVolume: 1.0)
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    }
                    .font(.caption)
                }

                Section {
                    if playerManager.diagnosticLogs.isEmpty {
                        Text("暂无日志")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(playerManager.diagnosticLogs) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("[\(entry.category.rawValue)]")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.tint)
                                    Text(entry.timestamp, format: .dateTime.hour().minute().second())
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Text(entry.message)
                                    .font(.caption)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    HStack {
                        Text("事件日志（最近 \(playerManager.diagnosticLogs.count) 条）")
                        Spacer()
                        Button("复制") {
                            let text = playerManager.diagnosticLogs
                                .map { "[\($0.category.rawValue)] \($0.message)" }
                                .joined(separator: "\n")
                            UIPasteboard.general.string = text
                        }
                        .font(.caption)
                        Button("清空") {
                            playerManager.clearDiagnosticLogs()
                        }
                        .font(.caption)
                    }
                }
            }
            .navigationTitle("真机诊断")
        }
    }

    private func metricBadge(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
    }
}

private struct VolumeWaveformChart: View {
    let samples: [VolumeSample]
    let baseline: Float
    let minSafe: Float
    let maxSafe: Float

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height

            func yPos(_ volume: Float) -> CGFloat {
                let clamped = CGFloat(min(max(volume, 0), 1))
                return h * (1.0 - clamped)
            }

            // Safe clamping zone [0.1875, 0.8125]
            let safeTop = yPos(maxSafe)
            let safeBottom = yPos(minSafe)
            let safeRect = CGRect(x: 0, y: safeTop, width: w, height: safeBottom - safeTop)
            context.fill(Path(safeRect), with: .color(.green.opacity(0.08)))

            // Safe zone dashed bounds
            for bound in [minSafe, maxSafe] {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: yPos(bound)))
                p.addLine(to: CGPoint(x: w, y: yPos(bound)))
                context.stroke(
                    p,
                    with: .color(.green.opacity(0.4)),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                )
            }

            // Baseline line
            var basePath = Path()
            basePath.move(to: CGPoint(x: 0, y: yPos(baseline)))
            basePath.addLine(to: CGPoint(x: w, y: yPos(baseline)))
            context.stroke(basePath, with: .color(.orange), lineWidth: 1.5)

            // Sample polyline
            guard samples.count >= 2 else { return }
            var linePath = Path()
            for (idx, sample) in samples.enumerated() {
                let x = w * CGFloat(idx) / CGFloat(max(samples.count - 1, 1))
                let pt = CGPoint(x: x, y: yPos(sample.volume))
                if idx == 0 {
                    linePath.move(to: pt)
                } else {
                    linePath.addLine(to: pt)
                }
            }
            context.stroke(linePath, with: .color(.blue), lineWidth: 2)

            // Dots for each sample
            for (idx, sample) in samples.enumerated() {
                let x = w * CGFloat(idx) / CGFloat(max(samples.count - 1, 1))
                let y = yPos(sample.volume)
                let dotRect = CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)
                let color: Color = sample.isSuppressed ? .gray : .blue
                context.fill(Path(ellipseIn: dotRect), with: .color(color))
            }
        }
        .background(.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}
