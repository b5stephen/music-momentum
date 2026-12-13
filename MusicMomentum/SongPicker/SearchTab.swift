//
//  SearchTab.swift
//  MusicMomentum
//

#if os(iOS)
import SwiftData
import SwiftUI

/// The way to choose what to practise on iPhone and iPad, as a tab or beside
/// the floating card. Its
/// navigator belongs to `RootTabView`, so after practising track 6 of an
/// album the tab is still on that album for track 7; the sheet it replaced
/// lost its place on every swipe.
struct SearchTab: View {
    @Bindable var navigator: PickerNavigator
    let controller: PlaybackController
    let onPractise: () -> Void

    @Environment(\.besideCardSide) private var besideCardSide
    @State private var isSearchPresented = false

    static let prompt = "Saved, your library and Apple Music"

    var body: some View {
        NavigationStack(path: $navigator.path) {
            Group {
                if controller.hasMusicAccess {
                    PractisePickerContent(navigator: navigator)
                } else if controller.isMusicAccessUndecided {
                    SearchAccessIntro { Task { _ = await controller.requestAuthorizationIfNeeded() } }
                } else {
                    SearchNoAccess()
                }
            }
            .modifier(SearchTabChrome(
                navigator: navigator, isPresented: $isSearchPresented,
                hasField: controller.hasMusicAccess, besideCardSide: besideCardSide
            ))
            // A pushed page has its own field, which takes it there.
            .takesSearchFocus(
                $isSearchPresented, isShowing: navigator.path.isEmpty, hasField: controller.hasMusicAccess
            )
        }
        .practisePicking(controller: controller, onPractise: onPractise)
        .pickerEnvironment(navigator)
        .environment(\.pickerPageSearchPrompt, Self.prompt)
    }
}

/// The tab's title and pinned field, or beside the floating card Saved's
/// layout: no title, the switch leading and the field in the trailing
/// corner, where Saved's sits, so swapping pages moves nothing in the bar.
/// Without access there's no field: there would be nothing it could find.
private struct SearchTabChrome: ViewModifier {
    @Bindable var navigator: PickerNavigator
    @Binding var isPresented: Bool
    let hasField: Bool
    let besideCardSide: Binding<BesideCardSide>?

    func body(content: Content) -> some View {
        if let besideCardSide {
            searchField(content, placement: .automatic)
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        BesideCardSwitch(side: besideCardSide) { navigator.path.removeAll() }
                    }
                }
        } else {
            // iOS 27 moved the search tab into the tab bar and its field up here,
            // hidden until a pull; iOS 26 keeps it at the bottom either way.
            searchField(content, placement: .navigationBarDrawer(displayMode: .always))
                .navigationTitle("Search")
        }
    }

    @ViewBuilder
    private func searchField(_ content: Content, placement: SearchFieldPlacement) -> some View {
        if hasField {
            content
                .searchable(text: $navigator.searchTerm, isPresented: $isPresented, placement: placement, prompt: SearchTab.prompt)
                .searchScopes($navigator.scope) {
                    ForEach(PickerScope.allCases) { Text($0.title).tag($0) }
                }
        } else {
            content
        }
    }
}

/// Before the system prompt, so its question comes with a reason: Search
/// used to ask as it first appeared, which beside the card meant at launch.
private struct SearchAccessIntro: View {
    let onAllow: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Find a song to practise", systemImage: "music.note")
        } description: {
            Text("Search your library and Apple Music for any song to slow down and loop. Music Momentum needs your permission to use Apple Music.")
        } actions: {
            Button("Allow Apple Music Access", action: onAllow)
                .buttonStyle(CallToActionButtonStyle())
        }
    }
}

/// Once denied the system won't prompt again, so the button goes to Settings.
private struct SearchNoAccess: View {
    var body: some View {
        ContentUnavailableView {
            Label("Apple Music access needed", systemImage: "lock")
        } description: {
            Text("Searching your library and Apple Music needs access. Allow it in Settings › Music Momentum › Media & Apple Music.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(CallToActionButtonStyle())
        }
    }
}

// MARK: - Previews

private struct SearchTabPreview: View {
    var searchTerm = ""
    var scope = PickerScope.all
    @State private var navigator = PickerNavigator()
    @State private var controller = PlaybackController()

    var body: some View {
        SearchTab(navigator: navigator, controller: controller) {}
            .onAppear {
                navigator.searchTerm = searchTerm
                navigator.scope = scope
            }
    }
}

@MainActor
private func searchPreviewContainer() -> ModelContainer {
    let container = try! AppSchema.inMemoryContainer()
    SavedSong.save(songID: "1", title: "Count on Me", artistName: "Bruno Mars", artworkData: nil, speed: 0.75, in: container.mainContext)
    SavedSong.save(songID: "2", title: "Little Wing", artistName: "Jimi Hendrix", artworkData: nil, speed: 0.6, in: container.mainContext)
    return container
}

#Preview("Browsing") {
    SearchTabPreview()
        .modelContainer(searchPreviewContainer())
}

#Preview("Saved scope") {
    SearchTabPreview(searchTerm: "i", scope: .saved)
        .modelContainer(searchPreviewContainer())
}

#Preview("Not yet asked") {
    NavigationStack {
        SearchAccessIntro {}
            .navigationTitle("Search")
    }
}

#Preview("No access") {
    NavigationStack {
        SearchNoAccess()
            .navigationTitle("Search")
    }
}
#endif
