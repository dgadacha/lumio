import Foundation

/// Langue de l'interface : le français, ou l'anglais pour tous les autres réglages du Mac.
/// Les textes sont écrits en français dans le code et passent par `L(...)` ; leur traduction
/// vit dans `Resources/en.lproj/Localizable.strings`, avec le texte français pour clé.
enum Lang: String {
    case fr, en

    /// Choisie une fois au lancement, d'après la langue du Mac (ou celle fixée pour l'app
    /// dans Réglages Système → Général → Langue et région → Applications).
    static let current: Lang = Bundle.main.preferredLocalizations.first?.hasPrefix("fr") == true ? .fr : .en

    static var isFrench: Bool { current == .fr }

    /// Pour les dates, les nombres et les noms de langues.
    static let locale = Locale(identifier: current == .fr ? "fr_FR" : "en_US")

    /// Langue dans laquelle Claude doit rédiger, à glisser dans un prompt écrit en français :
    /// « en français » ou « en anglais ».
    static var promptName: String { current == .fr ? "en français" : "en anglais" }

    fileprivate static let table: [String: String] = {
        guard current == .en,
              let url = Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "en"),
              let dictionary = NSDictionary(contentsOf: url) as? [String: String] else { return [:] }
        return dictionary
    }()

    /// Sous le pilote de test, note les textes sans traduction dans le fichier donné par `LUMIO_L10N_LOG`.
    fileprivate static let missingLog: URL? = {
        let env = ProcessInfo.processInfo.environment
        guard env["LUMIO_DEBUG"] != nil, let path = env["LUMIO_L10N_LOG"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }()
    fileprivate static let lock = NSLock()
    fileprivate static var reported = Set<String>()

    fileprivate static func report(_ key: String) {
        guard let missingLog else { return }
        lock.lock(); defer { lock.unlock() }
        guard reported.insert(key).inserted, let data = (key.replacingOccurrences(of: "\n", with: "\\n") + "\n").data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: missingLog) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else {
            try? data.write(to: missingLog)
        }
    }
}

/// Texte de l'interface dans la langue en cours. La clé est le texte français ; `{0}`, `{1}`…
/// y marquent l'emplacement des valeurs : `L("{0} chaînes suivies", count)`. Un suffixe `##sens` sépare
/// deux sens d'un même texte français (« Annuler » d'une alerte, « Annuler##défaire » d'un message).
func L(_ key: String, _ values: Any...) -> String {
    var text = key
    if Lang.current == .en, let translated = Lang.table[key] {
        text = translated
    } else {
        if Lang.current == .en { Lang.report(key) }
        // « Annuler##défaire » : ce qui suit ## distingue deux sens d'un même mot français, sans s'afficher.
        if let mark = text.range(of: "##") { text = String(text[..<mark.lowerBound]) }
    }
    for (index, value) in values.enumerated() {
        text = text.replacingOccurrences(of: "{\(index)}", with: "\(value)")
    }
    return text
}
