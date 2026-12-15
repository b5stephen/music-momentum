//
//  PickerRowList.swift
//  MusicMomentum
//

import SwiftUI

/// The picker's rows, whichever page they're on: a plain `List` on iOS. The
/// Mac lays them out itself. Search results' sections appearing and filling
/// as two searches land crashed SwiftUI's AppKit-backed list mid-diff
/// (`TableViewListCore_Mac2`), and a list's separators ran the window's
/// width past rows that stop short of it.
struct PickerRowList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) { content }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
        }
        #else
        List { Group { content }.pickerRows() }
            .listStyle(.plain)
        #endif
    }
}
