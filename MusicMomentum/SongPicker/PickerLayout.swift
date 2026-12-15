//
//  PickerLayout.swift
//  MusicMomentum
//

/// How a `PagedLibraryList` lays its items out.
enum PickerLayout {
    case rows
    /// Albums, recognised by their covers. Columns fill whatever width
    /// the picker has: two on a phone, more in an iPad sheet or a Mac
    /// dialog that's been widened.
    case covers
    /// Artists, as covers but round.
    case roundCovers

    // A Mac window fits several times as many covers as rows holding little
    // but a name; iOS keeps the rows.
    #if os(macOS)
    static let artists = roundCovers
    static let playlists = covers
    #else
    static let artists = rows
    static let playlists = rows
    #endif
}
