//
//  TapChoice.swift
//  MusicMomentum
//

/// What tapping a song in the Search tab does besides loading it. Every
/// choice ends in Practice; a song that's already saved just loads.
enum TapChoice: String, CaseIterable, Identifiable {
    case practise, saveAndPractise, ask

    var id: Self { self }

    /// Per device rather than synced: it's how this person likes to browse.
    static let storageKey = "searchTapChoice"

    var title: String {
        switch self {
        case .practise: "Practise"
        case .saveAndPractise: "Save & Practise"
        case .ask: "Ask Each Time"
        }
    }

    var detail: String {
        switch self {
        case .practise: "Loads it in Practice"
        case .saveAndPractise: "Adds it to Saved and loads it"
        case .ask: "Shows the song first"
        }
    }
}
