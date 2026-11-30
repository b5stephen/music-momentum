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
    let onSelect: (Song) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picked = PickedSong()
    @State private var navigator = PickerNavigator()

    @State private var searchTerm = ""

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
        .modifier(pickerEnvironment)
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
                .searchable(text: $searchTerm, prompt: "Saved, your library and Apple Music")
        }
        .modifier(pickerEnvironment)
        #endif
    }

    private var pickerEnvironment: PickerEnvironment {
        PickerEnvironment(picked: picked, navigator: navigator, searchTerm: searchTerm)
    }

    private var isSearching: Bool {
        !searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var content: some View {
        Group {
            if isSearching {
                SongSearchResults(term: searchTerm) { choose($0) }
            } else {
                LibraryBrowseView { choose($0) }
            }
        }
        .navigationDestination(for: LibraryPage.self) { page in
            LibraryPageView(page: page) { choose($0) }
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

private struct PickerEnvironment: ViewModifier {
    let picked: PickedSong
    let navigator: PickerNavigator
    let searchTerm: String

    func body(content: Content) -> some View {
        content
            .environment(\.pickedSong, picked)
            .environment(\.pickerNavigator, navigator)
            // On the Mac the field is outside the stack, so typing from a
            // page drilled into left it on top of the results.
            .onChange(of: searchTerm) {
                picked.clear()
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
