import Foundation

struct VolumeSample: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let volume: Float
    let baseline: Float
    let isSuppressed: Bool
}

struct DiagnosticLogEntry: Identifiable, Sendable {
    enum Category: String, Sendable {
        case gesture = "手势"
        case volume = "音量"
        case route = "路由"
        case player = "播放"
        case parser = "解析"
    }

    let id = UUID()
    let timestamp: Date
    let category: Category
    let message: String
}
