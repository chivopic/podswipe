import SwiftUI

struct ShownotesSheetView: View {
    let episode: PodcastEpisode
    let onJumpToTimestamp: (TimeInterval) -> Void

    @Environment(\.dismiss) private var dismiss

    private var timestamps: [ShownotesTimestampMatch] {
        guard let notes = episode.shownotes else { return [] }
        return ShownotesTimestampParser.extractTimestamps(from: notes)
    }

    private var plainText: String {
        guard let notes = episode.shownotes else { return "暂无单集简介" }
        let stripped = ShownotesTimestampParser.stripHTML(notes)
        return stripped.isEmpty ? "暂无单集简介" : stripped
    }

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
                    Text(plainText)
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
        }
    }
}
