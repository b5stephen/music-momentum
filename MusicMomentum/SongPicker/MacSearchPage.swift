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
    /// Laid over a cover's mesh, which can be bright enough to lose the
    /// rows' small secondary text.
    var shade: Color?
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
        .background { shade?.ignoresSafeArea() }
        .pickerEnvironment(navigator)
        // A pick left on another page would be opened by Return unseen.
        .onChange(of: navigator.path) { navigator.picked.clear() }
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

@MainActor
private func previewOver(red: Double, green: Double, blue: Double, term: String = "blue", picking: String? = nil) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    SavedSong.save(songID: "1", title: "Blue in Green", artistName: "Miles Davis", artworkData: nil, speed: 0.55, in: context)
    SavedSong.save(songID: "2", title: "Blue Bossa", artistName: "Joe Henderson", artworkData: nil, speed: 0.8, in: context)
    SavedSong.save(songID: "3", title: "Blue Train", artistName: "John Coltrane", artworkData: nil, speed: 0.7, in: context)
    let search = MacSongSearch()
    search.term = term
    search.navigator.picked.savedID = picking
    let palette = ArtworkPalette(cover: OKLCH(red: red, green: green, blue: blue))
    return MacSearchPage(search: search, shade: palette.searchShade) {
        LoadedSongLabel(title: "Slow Burn Avenue", artist: "The Kettle Lines", artwork: nil, percent: 60)
    }
    .macSearchPicking(search)
    .modifier(ArtworkGround(palette: palette, isPlaying: false))
    // A light Mac's, as the window passes on, which the menu button showed.
    .environment(\.systemColorScheme, .light)
    .modelContainer(container)
}

#Preview("Over gold", traits: .fixedLayout(width: 900, height: 440)) {
    previewOver(red: 0.95, green: 0.75, blue: 0.2)
}

#Preview("Over orange", traits: .fixedLayout(width: 900, height: 440)) {
    previewOver(red: 0.95, green: 0.4, blue: 0.2)
}

#Preview("Over a pale cover", traits: .fixedLayout(width: 900, height: 440)) {
    previewOver(red: 0.85, green: 0.85, blue: 0.82)
}

#Preview("Browsing over gold", traits: .fixedLayout(width: 1000, height: 560)) {
    previewOver(red: 0.95, green: 0.75, blue: 0.2, term: "", picking: "3")
}

#Preview("Wide, a row picked", traits: .fixedLayout(width: 1280, height: 440)) {
    previewOver(red: 0.18, green: 0.42, blue: 0.45, picking: "3")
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
