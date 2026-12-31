// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Translations are plain Swift tables, so the command line tool and the app share them
/// without a resource bundle. The English text is the key and the fallback.
public enum Strings {
    public static var available: [String] { ["en"] + tables.keys.sorted() }

    /// Follows the system language, or the language chosen for the app in System Settings.
    public static var language = Bundle.preferredLocalizations(from: available, forPreferences: Locale.preferredLanguages).first ?? "en"
    public static var locale = Locale.current
    public static var isRightToLeft: Bool { Locale.Language(identifier: language).characterDirection == .rightToLeft }
}

public func tr(_ key: String, _ args: String...) -> String {
    let text = Strings.tables[Strings.language]?[key] ?? key
    return args.isEmpty ? text : String(format: text, arguments: args)
}

public func percent(_ value: Int) -> String {
    (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)).locale(Strings.locale))
}

public func minutes(_ value: Int) -> String {
    Measurement(value: Double(value), unit: UnitDuration.minutes)
        .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))).locale(Strings.locale))
}

public func temperature(_ celsius: Double) -> String {
    Measurement(value: celsius, unit: UnitTemperature.celsius)
        .formatted(.measurement(width: .abbreviated, usage: .general, numberFormatStyle: .number.precision(.fractionLength(0))).locale(Strings.locale))
}
