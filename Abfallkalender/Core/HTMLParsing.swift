import Foundation

struct KSBHTMLParser {
    private let monthMap: [String: Int] = [
        "Januar": 1,
        "Februar": 2,
        "März": 3,
        "April": 4,
        "Mai": 5,
        "Juni": 6,
        "Juli": 7,
        "August": 8,
        "September": 9,
        "Oktober": 10,
        "November": 11,
        "Dezember": 12
    ]

    func parseSuggestions(from html: String) -> [SearchSuggestion] {
        let liBlocks = matches(of: #"<li[^>]*>.*?</li>"#, in: html, dotMatchesLineSeparators: true)
        return liBlocks.compactMap { block in
            let spans = captures(of: #"<span[^>]*>(.*?)</span>"#, in: block, dotMatchesLineSeparators: true)
            guard spans.count >= 3,
                  let id = Int(spans[0].decodedHTML.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let areaID = Int(spans[1].decodedHTML.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                return nil
            }

            let label = spans[2]
                .decodedHTML
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return SearchSuggestion(id: id, areaID: areaID, label: label)
        }
    }

    func parseCalendar(from html: String, calendar: Calendar = Calendar.ksDefault) -> [WastePickup] {
        // The provider returns several calendar years in one document, sometimes with repeated headings.
        let sections = html.components(separatedBy: "Entsorgungskalender").dropFirst()
        var seen = Set<String>()
        return sections.flatMap { section -> [WastePickup] in
            guard let year = parseYear(from: section) else { return [] }
            return parseMonths(in: section, year: year, calendar: calendar)
        }
        .filter { seen.insert($0.id).inserted }
        .sorted { $0.date < $1.date }
    }

    private func parseMonths(in html: String, year: Int, calendar: Calendar) -> [WastePickup] {

        let monthPattern = #"<div id = 'monat'><h1>([^<]+)</h1>(.*?)</div><!--### ende <div id = 'monat'> ###-->"#
        let dayPattern = #"<div id = 'tag' class = '[^']*'><div class = 'innerWrap'><div id = 'tag_nr'><p>([^<]+)</p></div><div id = 'tag_wochentag'><p>[^<]*</p></div><div id='tag_tonnen'>(.*?)</div></div></div><!--### ende <div id = 'tag'> ###-->"#

        let monthMatches = regexMatches(of: monthPattern, in: html, dotMatchesLineSeparators: true)

        var pickups: [WastePickup] = []
        for monthMatch in monthMatches {
            guard monthMatch.count >= 3 else { continue }
            let monthName = monthMatch[1].decodedHTML
            guard let month = monthMap[monthName] else { continue }

            let monthBody = monthMatch[2]
            let dayMatches = regexMatches(of: dayPattern, in: monthBody, dotMatchesLineSeparators: true)
            for dayMatch in dayMatches {
                guard dayMatch.count >= 3 else { continue }
                guard let day = parseDayNumber(dayMatch[1]) else { continue }
                guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
                    continue
                }

                let tonnenHTML = dayMatch[2]
                let imageTags = matches(of: #"<img[^>]*>"#, in: tonnenHTML, dotMatchesLineSeparators: true)
                for imageTag in imageTags {
                    let title = firstCapture(of: #"title\s*=\s*'([^']*)'"#, in: imageTag) ?? ""
                    let src = firstCapture(of: #"src\s*=\s*'([^']+)'"#, in: imageTag) ?? ""
                    let type = WasteType.resolve(title: title.decodedHTML, iconURL: src)
                    pickups.append(WastePickup(date: date, type: type, iconURL: URL(string: src)))
                }
            }
        }

        return pickups
    }

    private func parseYear(from html: String) -> Int? {
        guard let yearString = firstCapture(of: #"^\s+(\d{4})\s+-"#, in: html),
              let year = Int(yearString) else {
            return nil
        }
        return year
    }

    private func parseDayNumber(_ rawDay: String) -> Int? {
        let cleaned = rawDay
            .decodedHTML
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Int(cleaned)
    }

    private func matches(of pattern: String, in text: String, dotMatchesLineSeparators: Bool) -> [String] {
        regexMatches(of: pattern, in: text, dotMatchesLineSeparators: dotMatchesLineSeparators)
            .compactMap { $0.first }
    }

    private func captures(of pattern: String, in text: String, dotMatchesLineSeparators: Bool) -> [String] {
        regexMatches(of: pattern, in: text, dotMatchesLineSeparators: dotMatchesLineSeparators)
            .compactMap { $0.count > 1 ? $0[1] : nil }
    }

    private func firstCapture(of pattern: String, in text: String) -> String? {
        regexMatches(of: pattern, in: text, dotMatchesLineSeparators: true)
            .first?
            .dropFirst()
            .first
    }

    private func regexMatches(of pattern: String, in text: String, dotMatchesLineSeparators: Bool) -> [[String]] {
        let options: NSRegularExpression.Options = dotMatchesLineSeparators ? [.dotMatchesLineSeparators] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return []
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).map { match in
            (0..<match.numberOfRanges).compactMap { index in
                let captureRange = match.range(at: index)
                guard captureRange.location != NSNotFound,
                      let swiftRange = Range(captureRange, in: text) else {
                    return nil
                }
                return String(text[swiftRange])
            }
        }
    }
}

private extension String {
    var decodedHTML: String {
        return self
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&ouml;", with: "ö")
            .replacingOccurrences(of: "&auml;", with: "ä")
            .replacingOccurrences(of: "&uuml;", with: "ü")
            .replacingOccurrences(of: "&Ouml;", with: "Ö")
            .replacingOccurrences(of: "&Auml;", with: "Ä")
            .replacingOccurrences(of: "&Uuml;", with: "Ü")
            .replacingOccurrences(of: "&szlig;", with: "ß")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }
}

private extension Calendar {
    static let ksDefault: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "de_DE")
        return calendar
    }()
}
