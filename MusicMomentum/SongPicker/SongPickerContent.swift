//
//  SongPickerContent.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// What the picker shows inside whatever stack holds it: browsing with
/// nothing typed, results once something is, and the pages pushed from
/// either. The sheets, the Search tab and Saved's search beside the floating
/// card all build on it, each with its own chrome and `PickerNavigator`.
struct SongPickerContent: View {
    let navigator: PickerNavigator
    let onSelect: (Song) -> Void

    var body: some View {
        Group {
            if navigator.isSearching {
                SongSearchResults(term: navigator.searchTerm, onSelect: onSelect)
            } else {
                LibraryBrowseView(onSelect: onSelect)
            }
        }
        .pickerDestinations(onSelect: onSelect)
    }
}

extension EnvironmentValues {
    /// Beside the floating card, where the cover's glow shows through the
    /// page, so white rows would box the results off from it as they would
    /// Saved's own.
    @Entry var pickerClearsRows = false
    /// Set by the Search tab, whose pages each show its field: iOS keeps a
    /// root's field off the pages pushed from it and brings the tab bar
    /// back, so searching from an album meant going back first.
    @Entry var pickerPageSearchPrompt: String?
}

extension View {
    /// Goes on a picker List's content, since a row background set on the
    /// List itself never reaches its rows.
    func pickerRows() -> some View {
        modifier(PickerRows())
    }

    func pickerDestinations(onSelect: @escaping (Song) -> Void) -> some View {
        navigationDestination(for: LibraryPage.self) { page in
            LibraryPageView(page: page, onSelect: onSelect)
                .modifier(PickerPageBackground())
                .modifier(PickerPageSearch(page: page, onSelect: onSelect))
                #if os(macOS)
                // The sheet draws its own bar for a page (`PickerPageBar`).
                // Not on `LibraryPageView`, which the window's search page
                // shows without a stack: there it hid the window's toolbar.
                .navigationBarBackButtonHidden()
                .toolbar(removing: .title)
                .toolbarVisibility(.hidden, for: .automatic)
                #endif
        }
    }

    /// Hands the rows their navigator and pick, pops the stack when the
    /// search changes and shows what a Go to … couldn't do. Outside the
    /// stack, so the Mac's field, which sits above it, is covered too.
    func pickerEnvironment(_ navigator: PickerNavigator) -> some View {
        modifier(PickerEnvironment(navigator: navigator))
    }
}

private struct PickerEnvironment: ViewModifier {
    let navigator: PickerNavigator

    @Environment(\.pickerPageSearchPrompt) private var pageSearchPrompt

    func body(content: Content) -> some View {
        content
            .environment(\.pickedSong, navigator.picked)
            .environment(\.pickerNavigator, navigator)
            // On the Mac the field is outside the stack, so typing from a
            // page drilled into left it on top of the results.
            .onChange(of: navigator.searchTerm) {
                navigator.picked.clear()
                // The Search tab's pages search in place instead.
                if pageSearchPrompt == nil { navigator.path.removeAll() }
            }
            .alert(
                navigator.failure ?? "",
                isPresented: Binding(
                    get: { navigator.failure != nil },
                    set: { if !$0 { navigator.failure = nil } }
                )
            ) {}
    }
}

private struct PickerRows: ViewModifier {
    @Environment(\.pickerClearsRows) private var clears

    func body(content: Content) -> some View {
        content.listRowBackground(clears ? Color.clear : nil)
    }
}

/// A pushed page's field searches from where it is: the results cover the
/// page rather than popping it, since iOS won't pop a page whose search is
/// active, and clearing the search leaves the album or artist in place for
/// the next track. In the tab the field sits under the title, pinned: at
/// the bottom as a bottom-bar item it slid under the tab bar, and hiding the
/// tab bar to make room left the Search page without its field on the way
/// back. Beside the floating card it keeps the root's corner of the bar.
private struct PickerPageSearch: ViewModifier {
    let page: LibraryPage
    let onSelect: (Song) -> Void

    @Environment(\.pickerPageSearchPrompt) private var prompt
    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.pickerClearsRows) private var clears
    #if os(iOS)
    @Environment(\.besideCardSide) private var besideCardSide
    #endif
    @State private var isPresented = false
    /// Whether the search was started on this page, so an album opened
    /// from its results shows the album, and Back finds the results again.
    @State private var searchedHere = false

    func body(content: Content) -> some View {
        #if os(iOS)
        if let prompt, let navigator {
            @Bindable var navigator = navigator
            let covers = searchedHere && navigator.isSearching
            content
                // Hidden rather than painted over where the glow shows
                // through, so the page stays put under the results.
                .opacity(covers && clears ? 0 : 1)
                .overlay {
                    if covers {
                        SongSearchResults(term: navigator.searchTerm, onSelect: onSelect)
                            .background(clears ? Color.clear : Color.systemBackground)
                    }
                }
                .searchable(
                    text: $navigator.searchTerm, isPresented: $isPresented,
                    placement: besideCardSide == nil ? .navigationBarDrawer(displayMode: .always) : .automatic,
                    prompt: prompt
                )
                .takesSearchFocus($isPresented, isShowing: navigator.path.last == page)
                .toolbar {
                    // Beside the card every page in Search keeps the switch
                    // beside its back button: with only the button, getting
                    // from an album deep in an artist back to Search or to
                    // Saved took a tap per page.
                    if let besideCardSide {
                        ToolbarItem(placement: .topBarLeading) {
                            BesideCardSwitch(side: besideCardSide) { navigator.path.removeAll() }
                        }
                    }
                }
                .onChange(of: isPresented) { updateSearchedHere(navigator) }
                .onChange(of: navigator.isSearching) { updateSearchedHere(navigator) }
        } else {
            content
        }
        #else
        content
        #endif
    }

    /// Kept while the field is focused, so clearing it with ⓧ and typing
    /// again still shows the results; forgotten once it's dismissed empty.
    private func updateSearchedHere(_ navigator: PickerNavigator) {
        if isPresented {
            searchedHere = true
        } else if !navigator.isSearching {
            searchedHere = false
        }
    }
}

/// A pushed page gets the stack's opaque background of its own, which the
/// root's clear one doesn't reach.
private struct PickerPageBackground: ViewModifier {
    @Environment(\.pickerClearsRows) private var clears

    func body(content: Content) -> some View {
        #if os(iOS)
        if clears {
            content.containerBackground(.clear, for: .navigation)
        } else {
            content
        }
        #else
        content
        #endif
    }
}
