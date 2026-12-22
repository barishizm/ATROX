import Foundation

/// A CSV file as rows keyed by column name. Reads what the export screens of other apps write: commas or semicolons,
/// quoted fields with line breaks and doubled quotes, a byte order mark, Windows line ends.
struct CSVTable {
    let columns: [String]
    let rows: [[String: String]]

    init?(_ text: String) {
        var text = text
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        guard let firstLine = text.split(whereSeparator: \.isNewline).first else { return nil }
        let delimiter = [Character(","), ";", "\t"].max { a, b in
            firstLine.count { $0 == a } < firstLine.count { $0 == b }
        } ?? ","
        var records = Self.records(in: text, delimiter: delimiter)
        guard !records.isEmpty else { return nil }
        columns = records.removeFirst().map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let names = columns
        rows = records.filter { $0.contains { !$0.isEmpty } }.map { record in
            Dictionary(zip(names, record), uniquingKeysWith: { first, _ in first })
        }
    }

    private static func records(in text: String, delimiter: Character) -> [[String]] {
        var records: [[String]] = [], record: [String] = [], field = ""
        var isQuoted = false
        var index = text.startIndex
        func next(_ i: String.Index) -> Character? {
            let after = text.index(after: i)
            return after < text.endIndex ? text[after] : nil
        }
        while index < text.endIndex {
            let character = text[index]
            if isQuoted {
                if character == "\"" {
                    if next(index) == "\"" { field.append("\""); index = text.index(after: index) } else { isQuoted = false }
                } else {
                    field.append(character)
                }
            } else if character == "\"" {
                isQuoted = true
            } else if character == delimiter {
                record.append(field); field = ""
            } else if character.isNewline {
                record.append(field); field = ""
                records.append(record); record = []
            } else {
                field.append(character)
            }
            index = text.index(after: index)
        }
        if !field.isEmpty || !record.isEmpty { record.append(field); records.append(record) }
        return records
    }
}
