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

struct SongPickerView: View {
    /// A Mac sheet says what it will do: "Open" from Change Song, "Add" from
    /// the sidebar's +. iOS picks on tap and shows neither button.
    var title = "Choose Song"
    var confirmTitle = "Open"
    /// Where the rows' + puts a song without choosing it. A picker opened
    /// from inside a list targets the list, as its title says; `nil` hides the
    /// + where choosing a song already saves it and nothing else would.
    var target: SaveTarget? = .saved
    let onSelect: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picked = PickedSong()

    @State private var searchTerm = ""

    var body: some View {
        #if os(macOS)
        // A sheet's toolbar on the Mac puts the title in its own band under the
        // search field, and lets the list scroll under the buttons, so the
        // dialog lays out its own chrome around the stack.
        VStack(spacing: 0) {
            header
            Divider()
            NavigationStack {
                // A message is only as tall as its text; without this the
                // whole dialog floats in the middle of the sheet.
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // The field is outside the stack, so typing only swapped its
            // root: a playlist drilled into stayed on top of the results.
            // A new stack per mode pops back to them.
            .id(isSearching)
            buttons
        }
        .modifier(PickerEnvironment(picked: picked, target: target, actionTitle: confirmTitle))
        .onChange(of: searchTerm) { picked.clear() }
        .frame(minWidth: 460, idealWidth: 520, minHeight: 520, idealHeight: 600)
        #else
        NavigationStack {
            content
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .searchable(text: $searchTerm, prompt: "Saved, your library and Apple Music")
                .onChange(of: searchTerm) { picked.clear() }
        }
        .modifier(PickerEnvironment(picked: picked, target: target, actionTitle: confirmTitle))
        #endif
    }

    private var isSearching: Bool {
        !searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var content: some View {
        if isSearching {
            SongSearchResults(term: searchTerm) { choose($0) }
        } else {
            LibraryBrowseView { choose($0) }
        }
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
            SearchField(text: $searchTerm, prompt: "Saved, your library and Apple Music")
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
                if let song = picked.song { choose(song) }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(picked.song == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Divider() }
    }
    #endif
}

private struct PickerEnvironment: ViewModifier {
    let picked: PickedSong
    let target: SaveTarget?
    let actionTitle: String

    func body(content: Content) -> some View {
        content
            .environment(\.pickedSong, picked)
            .environment(\.saveTarget, target)
            .environment(\.pickActionTitle, actionTitle)
            .showsSaveFeedback()
    }
}

// MARK: - Previews

#Preview("Browsing") {
    SongPickerView { _ in }
        .modelContainer(try! AppSchema.inMemoryContainer())
}

#Preview("Adding to a list") {
    let container = try! AppSchema.inMemoryContainer()
    let list = PracticeList.create(name: "Acoustic", in: container.mainContext)
    return SongPickerView(title: "Add Song to \u{201C}Acoustic\u{201D}", confirmTitle: "Add", target: .list(list)) { _ in }
        .modelContainer(container)
}
