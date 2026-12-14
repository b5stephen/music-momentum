//
//  MacSearchPage.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// The Mac search's full page, in place of Practice or Lists' table: every
/// result for what's typed, or browsing with nothing typed, and the albums
/// and artists pushed from either. Rows offer their buttons on hover, and
/// a double-click picks as Return does in the quick results. A footer,
/// when given, sits under the page and takes the way back from the header.
struct MacSearchPage<Footer: View>: View {
    let search: MacSongSearch
    @ViewBuilder var footer: Footer

    var body: some View {
        @Bindable var navigator = search.navigator
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let page = navigator.path.last {
                    PickerPageBar(page: page) { navigator.path.removeLast() }
                } else {
                    Text(navigator.isSearching ? "Results for \u{201C}\(navigator.searchTerm)\u{201D}" : "Your Library")
                        .font(.headline)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                    Spacer(minLength: 0)
                }
                if Footer.self == EmptyView.self {
                    backButton.padding(.trailing, 14)
                }
            }
            Divider()
            // No stack: see `PickerLink`.
            Group {
                if let page = navigator.path.last {
                    LibraryPageView(page: page) { search.pick($0) }
                        .id(page)
                } else {
                    SongPickerContent(navigator: navigator) { search.pick($0) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A page's list would cover the cover's colours.
            .scrollContentBackground(.hidden)
            if Footer.self != EmptyView.self {
                Divider()
                HStack(spacing: 12) {
                    footer
                    Spacer(minLength: 0)
                    backButton
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .pickerEnvironment(navigator)
    }

    /// Esc, once the field has let go of it.
    private var backButton: some View {
        Button("Back to \(search.mode.title)") { search.close() }
            .keyboardShortcut(.cancelAction)
    }
}

extension MacSearchPage where Footer == EmptyView {
    init(search: MacSongSearch) {
        self.init(search: search) { EmptyView() }
    }
}

// MARK: - Previews

#Preview("Browsing", traits: .fixedLayout(width: 900, height: 640)) {
    let container = try! AppSchema.inMemoryContainer()
    SavedSong.save(songID: "1", title: "Harbour Lights", artistName: "Mara Ellis", artworkData: nil, speed: 0.75, in: container.mainContext)
    let search = MacSongSearch()
    return MacSearchPage(search: search)
        .macSearchPicking(search)
        .modelContainer(container)
}

#Preview("Song loaded", traits: .fixedLayout(width: 900, height: 640)) {
    let container = try! AppSchema.inMemoryContainer()
    let search = MacSongSearch()
    search.term = "blue"
    return MacSearchPage(search: search) {
        LoadedSongLabel(title: "Slow Burn Avenue", artist: "The Kettle Lines", artwork: nil, percent: 60)
    }
    .macSearchPicking(search)
    .modelContainer(container)
}

#Preview("Results", traits: .fixedLayout(width: 900, height: 640)) {
    let container = try! AppSchema.inMemoryContainer()
    SavedSong.save(songID: "1", title: "Blue in Green", artistName: "Miles Davis", artworkData: nil, speed: 0.55, in: container.mainContext)
    let search = MacSongSearch()
    search.term = "blue"
    return MacSearchPage(search: search)
        .macSearchPicking(search)
        .modelContainer(container)
}
#endif
