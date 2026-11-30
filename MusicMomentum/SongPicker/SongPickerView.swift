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

/// The picker as a sheet: adding to Saved or a list everywhere, and the
/// Mac's Change Song. On iOS choosing what to practise is the Search tab.
struct SongPickerView: View {
    /// A Mac sheet says what it will do: "Open" from Change Song, "Add" from
    /// the sidebar's +. iOS picks on tap and shows neither button.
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
                .searchable(text: $navigator.searchTerm, prompt: "Saved, your library and Apple Music")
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
            SearchField(text: $navigator.searchTerm, prompt: "Saved, your library and Apple Music")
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

#if os(macOS)
/// A pushed page's title and back button. The stack's own bar, in a sheet,
/// was a large glass circle beside a title and subtitle that didn't line up
/// with it; this is the compact back chevron of a Mac window instead.
private struct PickerPageBar: View {
    let page: LibraryPage
    let back: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 24, height: 22)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("[", modifiers: .command)
            .help("Back")
            .accessibilityLabel("Back")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(page.title)
                    .font(.headline)
                    .lineLimit(1)
                if let source = page.source {
                    Text(source.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(-1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }
}
#endif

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
