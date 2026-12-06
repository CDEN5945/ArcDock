import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case korean = "ko"

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .system: "System Language"
        case .english: "English"
        case .korean: "한국어"
        }
    }
}

enum LanguageSettings {
    static let key = "appLanguage"

    static var current: AppLanguage {
        let value = UserDefaults.standard.string(forKey: key)
        return AppLanguage(rawValue: value ?? AppLanguage.system.rawValue) ?? .system
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [key: AppLanguage.system.rawValue])
    }
}

enum L10n {
    static func tr(_ key: String) -> String {
        let language: AppLanguage
        switch LanguageSettings.current {
        case .system:
            language = Locale.preferredLanguages.first?.hasPrefix("ko") == true ? .korean : .english
        default:
            language = LanguageSettings.current
        }
        let bundle: Bundle

        if language == .korean,
           let path = Bundle.module.path(forResource: "ko", ofType: "lproj"),
           let koreanBundle = Bundle(path: path) {
            bundle = koreanBundle
        } else {
            bundle = Bundle.module
        }

        return NSLocalizedString(
            key,
            tableName: "Localizable",
            bundle: bundle,
            value: key,
            comment: ""
        )
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: Locale.current, arguments: arguments)
    }
}
