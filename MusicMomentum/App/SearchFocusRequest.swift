//
//  SearchFocusRequest.swift
//  MusicMomentum
//

import SwiftUI

extension EnvironmentValues {
    /// Set by ⌘F or Find a Song for the page whose field should take the
    /// cursor. The page showing that field turns it off once it has.
    @Entry var searchFocusRequest: Binding<Bool>?
}

extension View {
    /// Presents this page's search when asked. A page that isn't the one
    /// showing, such as the Search tab's root under a pushed album, leaves
    /// the request for the page that is; one that has no field drops it, so
    /// it doesn't fire later when the field appears.
    func takesSearchFocus(_ isPresented: Binding<Bool>, isShowing: Bool = true, hasField: Bool = true) -> some View {
        modifier(SearchFocusTaker(isPresented: isPresented, isShowing: isShowing, hasField: hasField))
    }
}

private struct SearchFocusTaker: ViewModifier {
    @Binding var isPresented: Bool
    let isShowing: Bool
    let hasField: Bool

    @Environment(\.searchFocusRequest) private var request

    func body(content: Content) -> some View {
        content
            .onChange(of: request?.wrappedValue == true, initial: true) { take() }
            .onChange(of: isShowing) { take() }
    }

    private func take() {
        guard let request, request.wrappedValue else { return }
        if !hasField {
            request.wrappedValue = false
        } else if isShowing {
            isPresented = true
            request.wrappedValue = false
        }
    }
}
