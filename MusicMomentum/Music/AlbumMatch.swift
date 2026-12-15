//
//  AlbumMatch.swift
//  MusicMomentum
//

import Foundation

/// Finds an album among the ones a recording was released on, by name: a
/// library album and its catalog counterpart share no ID.
nonisolated enum AlbumMatch {
    /// The same name if there is one, else the same but for an edition
    /// ("Toto IV (Remastered)") or Apple's " - Single".
    static func index(of album: String, in titles: [String?]) -> Int? {
        let exact = folded(album)
        guard !exact.isEmpty else { return nil }
        let names = titles.map { $0.map(folded) }
        if let index = names.firstIndex(of: exact) { return index }
        let plain = withoutEdition(exact)
        return names.firstIndex { $0.map(withoutEdition) == plain }
    }

    private static func folded(_ title: String) -> String {
        title
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func withoutEdition(_ title: String) -> String {
        let plain = title.replacingOccurrences(
            of: #"(\s*(\([^()]*\)|\[[^\[\]]*\])|\s+-\s+(single|ep))+$"#,
            with: "",
            options: .regularExpression
        )
        // "(What's the Story)" is a whole title, not an edition.
        return plain.isEmpty ? title : plain
    }
}
