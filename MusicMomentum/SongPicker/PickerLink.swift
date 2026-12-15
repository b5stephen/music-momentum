//
//  PickerLink.swift
//  MusicMomentum
//

import SwiftUI

/// Opens a page of the picker. On the Mac it appends to the picker's own
/// path rather than being a `NavigationLink`: the window's search page has
/// no stack of its own, since a stack inside the window's split view pushed
/// over the whole column, toolbar and all. The sheets' stacks are bound to
/// the same path, so they push as before.
struct PickerLink<Label: View>: View {
    let page: LibraryPage
    @ViewBuilder var label: Label

    @Environment(\.pickerNavigator) private var navigator
    #if os(macOS)
    @Environment(\.pickedSong) private var picked
    #endif

    init(_ page: LibraryPage, @ViewBuilder label: () -> Label) {
        self.page = page
        self.label = label()
    }

    var body: some View {
        #if os(macOS)
        if let navigator {
            Button {
                navigator.path.append(page)
            } label: {
                label
                    .background(.primary.opacity(picked?.page == page ? 0.14 : 0), in: .rect(cornerRadius: 6))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: page) { label }
        }
        #else
        NavigationLink(value: page) { label }
        #endif
    }
}
