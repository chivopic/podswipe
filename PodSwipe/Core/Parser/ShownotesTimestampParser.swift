import Foundation

struct ShownotesTimestampMatch: Identifiable, Equatable, Sendable {
    let id = UUID()
    let label: String
    let seconds: TimeInterval
    let contextLine: String
}

enum ShownotesTimestampParser {
    /// Extracts clickable timestamps (HH:MM:SS or MM:SS) along with their surrounding line text.
    static func extractTimestamps(from rawShownotes: String) -> [ShownotesTimestampMatch] {
        let plain = stripHTML(rawShownotes)
        let lines = plain
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Matches 01:23:45 or 12:34 (not preceded/followed by another digit)
        let pattern = #"(?<!\d)(\d{1,2}:\d{2}(?::\d{2})?)(?!\d)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var matches: [ShownotesTimestampMatch] = []
        for line in lines {
            let range = NSRange(line.startIndex..., in: line)
            let found = regex.matches(in: line, options: [], range: range)
            for match in found {
                guard match.numberOfRanges >= 2,
                      let tsRange = Range(match.range(at: 1), in: line) else {
                    continue
                }
                let label = String(line[tsRange])
                if let seconds = parseTimestampToSeconds(label) {
                    matches.append(
                        ShownotesTimestampMatch(
                            label: label,
                            seconds: seconds,
                            contextLine: line
                        )
                    )
                }
            }
        }
        return matches
    }

    static func parseTimestampToSeconds(_ label: String) -> TimeInterval? {
        let parts = label.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2:
            let minutes = parts[0]
            let seconds = parts[1]
            guard seconds < 60 else { return nil }
            return TimeInterval(minutes * 60 + seconds)
        case 3:
            let hours = parts[0]
            let minutes = parts[1]
            let seconds = parts[2]
            guard minutes < 60, seconds < 60 else { return nil }
            return TimeInterval(hours * 3600 + minutes * 60 + seconds)
        default:
            return nil
        }
    }

    static func stripHTML(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var text = raw
        // Preserve line breaks from common block/break HTML tags
        let breakPatterns = [
            #"(?i)<br\s*/?>"#,
            #"(?i)</p>"#,
            #"(?i)</div>"#,
            #"(?i)</li>"#
        ]
        for p in breakPatterns {
            text = text.replacingOccurrences(of: p, with: "\n", options: .regularExpression)
        }
        // Strip remaining tags
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)

        // Decode common HTML entities
        text = text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")

        // Collapse excessive blank lines
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
