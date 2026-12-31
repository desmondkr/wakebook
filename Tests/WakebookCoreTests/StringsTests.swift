// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import WakebookCore

@Test func everyLanguageIsComplete() {
    #expect(Strings.tables.count == 26)
    let keys = Set(Strings.tables["de"]!.keys)
    for (language, table) in Strings.tables {
        #expect(Set(table.keys) == keys, "\(language)")
        for (key, text) in table {
            #expect(!text.trimmingCharacters(in: .whitespaces).isEmpty, "\(language): \(key)")
            #expect(text.components(separatedBy: "%").count == key.components(separatedBy: "%").count, "\(language): \(key)")
            #expect(text.contains("%@") == key.contains("%@"), "\(language): \(key)")
        }
    }
}

/// A text used in the code but missing in the tables would silently stay English.
@Test func everyUsedTextIsTranslated() throws {
    let keys = Set(Strings.tables["de"]!.keys)
    var used = Set(Problem.allCases.map(\.rawValue))
    let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources").standardized
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
    for case let file as URL in files where file.pathExtension == "swift" {
        for m in try String(contentsOf: file, encoding: .utf8).matches(of: #/\btr\("([^"]+)"/#) { used.insert(String(m.1)) }
    }
    #expect(used.count > 50)
    #expect(used.subtracting(keys).isEmpty, "\(used.subtracting(keys))")
}
