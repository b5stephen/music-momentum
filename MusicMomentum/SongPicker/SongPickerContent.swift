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
                SongSearchResults(term: navigator.searchTerm, savedOnly: navigator.scope == .saved, onSelect: onSelect)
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

    func body(content: Content) -> some View {
        content
            .environment(\.pickedSong, navigator.picked)
            .environment(\.pickerNavigator, navigator)
            // On the Mac the field is outside the stack, so typing from a
            // page drilled into left it on top of the results.
            .onChange(of: navigator.searchTerm) {
                navigator.picked.clear()
                navigator.path.removeAll()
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
