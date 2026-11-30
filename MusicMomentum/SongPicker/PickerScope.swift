//
//  PickerScope.swift
//  MusicMomentum
//

/// Where a search looks. Saved alone skips the library and Apple Music, for
/// finding a song already set up rather than one to add.
enum PickerScope: String, CaseIterable, Identifiable {
    case all, saved

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "All"
        case .saved: "Saved"
        }
    }
}
