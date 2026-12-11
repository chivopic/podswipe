import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class AirPodsRouteMonitor {
    private(set) var outputName: String = "未知输出"
    private(set) var outputPortType: String = "unknown"
    private(set) var isBluetoothConnected: Bool = false
    private(set) var isAirPodsConnected: Bool = false

    var onRouteChanged: (() -> Void)?
    var onDiagnosticLog: ((DiagnosticLogEntry.Category, String) -> Void)?

    @ObservationIgnored private nonisolated(unsafe) var routeObserver: NSObjectProtocol?

    init() {
        refreshCurrentRoute(logChange: false)
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshCurrentRoute(logChange: true)
                self?.onRouteChanged?()
            }
        }
    }

    deinit {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
        }
    }

    func isMatching(mode: RouteFilterMode) -> Bool {
        switch mode {
        case .airPodsOnly:
            return isAirPodsConnected
        case .anyBluetooth:
            return isBluetoothConnected
        case .allOutputsDebug:
            return true
        }
    }

    func refreshCurrentRoute(logChange: Bool = false) {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let primary = outputs.first else {
            outputName = "无音频输出"
            outputPortType = "none"
            isBluetoothConnected = false
            isAirPodsConnected = false
            return
        }

        outputName = primary.portName
        outputPortType = primary.portType.rawValue

        let bluetoothPorts: Set<AVAudioSession.Port> = [
            .bluetoothA2DP,
            .bluetoothHFP,
            .bluetoothLE
        ]
        isBluetoothConnected = outputs.contains { bluetoothPorts.contains($0.portType) }
        isAirPodsConnected = outputs.contains { output in
            bluetoothPorts.contains(output.portType) &&
            output.portName.localizedCaseInsensitiveContains("airpods")
        }

        if logChange {
            onDiagnosticLog?(
                .route,
                "音频路由变更：\(outputName) (\(outputPortType)) | AirPods=\(isAirPodsConnected ? "是" : "否")"
            )
        }
    }
}
