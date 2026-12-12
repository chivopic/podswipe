import SwiftUI

struct ShownotesSheetView: View {
    let episode: PodcastEpisode
    let onJumpToTimestamp: (TimeInterval) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var timestamps: [ShownotesTimestampMatch] = []
    @State private var plainText: String = ""

    var body: some View {
        NavigationStack {
            List {
                if !timestamps.isEmpty {
                    Section("时间戳速跳（点击直接跳转）") {
                        ForEach(timestamps) { item in
                            Button {
                                onJumpToTimestamp(item.seconds)
                                dismiss()
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(item.label)
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.tint.opacity(0.15), in: Capsule())
                                        .foregroundStyle(.tint)

                                    Text(item.contextLine)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }

                Section("完整 Shownotes") {
                    Text(plainText.isEmpty ? "暂无单集简介" : plainText)
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .padding(.vertical, 4)
                }
            }
            .navigationTitle("单集详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .task(id: episode.id) {
                let raw = episode.shownotes ?? ""
                let parsed = await Task.detached(priority: .userInitiated) {
                    (
                        ShownotesTimestampParser.extractTimestamps(from: raw),
                        ShownotesTimestampParser.stripHTML(raw)
                    )
                }.value
                timestamps = parsed.0
                plainText = parsed.1
            }
        }
    }
}
