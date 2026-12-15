//
//  ClaimParser.swift
//  Turns a spoken sentence like "Greek yogurt, expires Friday" into
//  a food name ("Greek yogurt") and an expiry date (the coming Friday).
//  English only. Used by the iPhone (speech) and the watch (dictation).
//
//  Understands: today, tonight, tomorrow, day after tomorrow, in/for N days or weeks
//  ("in three days", "2 weeks"), next week, weekdays ("Friday", "next Monday"),
//  and calendar dates ("December 20", "20 December", "12/20").
//

import Foundation

enum ClaimParser {

    struct Result: Equatable {
        var food: String?
        var date: Date?
    }

    private static let numberWords: [String: Int] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "thirteen": 13, "fourteen": 14, "fifteen": 15, "twenty": 20, "thirty": 30, "couple of": 2, "few": 3
    ]

    /// Words that introduce the date. Everything before the first one is the food.
    private static let dateKeywords = [
        "expires", "expire", "expiring", "expiry", "expiration", "exp",
        "best before", "use by", "good until", "good till", "good for", "lasts", "until", "till"
    ]

    static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Result {
        let original = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else { return Result(food: nil, date: nil) }
        let lower = original.lowercased()
        let today = calendar.startOfDay(for: now)

        var date: Date?
        /// Character offsets of the date phrase inside the sentence.
        var dateSpan: (start: Int, end: Int)?

        // 1. Relative phrases
        let numberPattern = "(\\d+|" + numberWords.keys.sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") + ")"
        let relative: [(pattern: String, days: (NSTextCheckingResult, String) -> Int?)] = [
            ("\\bday after tomorrow\\b", { _, _ in 2 }),
            ("\\b(today|tonight)\\b", { _, _ in 0 }),
            ("\\btomorrow\\b", { _, _ in 1 }),
            ("\\bnext week\\b", { _, _ in 7 }),
            ("\\b(?:in|for|within)?\\s*" + numberPattern + "\\s+(day|days|week|weeks)\\b(?:\\s+from now)?",
             { match, string in
                 guard let numberRange = Range(match.range(at: 1), in: string),
                       let unitRange = Range(match.range(at: 2), in: string) else { return nil }
                 let token = String(string[numberRange])
                 guard let n = Int(token) ?? numberWords[token] else { return nil }
                 return string[unitRange].hasPrefix("week") ? n * 7 : n
             })
        ]
        for rule in relative {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern),
                  let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
                  let days = rule.days(match, lower),
                  let range = Range(match.range, in: lower) else { continue }
            date = calendar.date(byAdding: .day, value: days, to: today)
            dateSpan = (lower.distance(from: lower.startIndex, to: range.lowerBound),
                        lower.distance(from: lower.startIndex, to: range.upperBound))
            break
        }

        // 2. Weekdays and calendar dates
        if date == nil,
           let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
           let match = detector.firstMatch(in: original, range: NSRange(original.startIndex..., in: original)),
           var found = match.date,
           let range = Range(match.range, in: original) {
            found = calendar.startOfDay(for: found)
            // "December 1" said on December 15 means next year.
            while found < today, let next = calendar.date(byAdding: .year, value: 1, to: found) {
                found = next
            }
            date = found
            dateSpan = (original.distance(from: original.startIndex, to: range.lowerBound),
                        original.distance(from: original.startIndex, to: range.upperBound))
        }

        // 3. Food = text before the first date keyword, otherwise the text minus the date phrase.
        var foodText = original
        if let keywordStart = firstKeyword(in: lower) {
            let offset = lower.distance(from: lower.startIndex, to: keywordStart)
            foodText = String(original.prefix(offset))
        } else if let dateSpan {
            foodText = String(original.prefix(dateSpan.start)) + " " + String(original.dropFirst(dateSpan.end))
        }

        return Result(food: cleanFood(foodText), date: date)
    }

    private static func firstKeyword(in lower: String) -> String.Index? {
        var best: String.Index?
        for keyword in dateKeywords {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: keyword) + "\\b"
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
                  let range = Range(match.range, in: lower) else { continue }
            // Ignore a keyword at the very start ("expires Friday yogurt" is unusual; keep food after it).
            if range.lowerBound == lower.startIndex { continue }
            if best == nil || range.lowerBound < best! { best = range.lowerBound }
        }
        return best
    }

    private static let edgeWords: Set<String> = ["it", "its", "it's", "and", "the", "my", "is", "on", "by", "of", "a", "some", "that", "which", "claim", "please", "date",
                                                   "expires", "expire", "expiring", "expiry", "exp", "until", "till", "lasts", "good"]

    private static func cleanFood(_ raw: String) -> String? {
        var words = raw
            .replacingOccurrences(of: "[,.;:!?\"]", with: " ", options: .regularExpression)
            .split(separator: " ")
            .map(String.init)
        while let first = words.first, edgeWords.contains(first.lowercased()) { words.removeFirst() }
        while let last = words.last, edgeWords.contains(last.lowercased()) { words.removeLast() }
        let food = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !food.isEmpty else { return nil }
        let capped = food.prefix(1).uppercased() + food.dropFirst()
        return String(capped.prefix(60))
    }
}
