//
//  SongPickerView.swift
//  MusicMomentum
//
//  Stands in for a `.musicPicker` modifier MusicKit doesn't ship (as of the
//  iOS 26.5 SDK it has no SwiftUI views beyond `ArtworkImage`).
//

import MusicKit
import SwiftData
import SwiftUI

/// The picker as a sheet, for adding to Saved or a list. Choosing what to
/// practise is the Search tab on iOS and the toolbar's search on the Mac.
struct SongPickerView: View {
    /// A Mac sheet says what it will do with its confirm button. iOS picks
    /// on tap and shows no button.
    var title = "Choose Song"
    var confirmTitle = "Open"
    let onSelect: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var navigator = PickerNavigator()

    var body: some View {
        #if os(macOS)
        // A sheet's toolbar on the Mac puts the title in its own band under the
        // search field, and lets the list scroll under the buttons, so the
        // dialog lays out its own chrome around the stack.
        VStack(spacing: 0) {
            header
            Divider()
            if let page = navigator.path.last {
                PickerPageBar(page: page) { navigator.path.removeLast() }
                Divider()
            }
            NavigationStack(path: $navigator.path) {
                // A message is only as tall as its text; without this the
                // whole dialog floats in the middle of the sheet.
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            buttons
        }
        .pickerEnvironment(navigator)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 520, idealHeight: 600)
        #else
        NavigationStack(path: $navigator.path) {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .searchable(text: $navigator.searchTerm, prompt: "Search for a song")
        }
        .pickerEnvironment(navigator)
        #endif
    }

    private var content: some View {
        SongPickerContent(navigator: navigator) { choose($0) }
    }

    private func choose(_ song: Song) {
        onSelect(song)
        dismiss()
    }

    #if os(macOS)
    private var header: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.headline)
            SearchField(text: $navigator.searchTerm, prompt: "Search for a song")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(confirmTitle) {
                if let song = navigator.picked.song { choose(song) }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(navigator.picked.song == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Divider() }
    }
    #endif
}

// MARK: - Previews

#Preview("Browsing") {
    SongPickerView { _ in }
        .modelContainer(try! AppSchema.inMemoryContainer())
}

#if os(macOS)
#Preview("Add to Saved, Mac") {
    SongPickerView(title: "Add Song to Saved", confirmTitle: "Add") { _ in }
        .modelContainer(try! AppSchema.inMemoryContainer())
}
#endif
