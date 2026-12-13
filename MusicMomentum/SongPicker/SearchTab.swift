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
                if controller.canUseMusic {
                    PractisePickerContent(navigator: navigator)
                } else {
                    SearchNoAccess()
                }
            }
            .modifier(SearchTabChrome(navigator: navigator, isPresented: $isSearchPresented, besideCardSide: besideCardSide))
            // A pushed page has its own field, which takes it there.
            .takesSearchFocus($isSearchPresented, isShowing: navigator.path.isEmpty)
        }
        .practisePicking(controller: controller, onPractise: onPractise)
        .pickerEnvironment(navigator)
        .environment(\.pickerPageSearchPrompt, Self.prompt)
        // The sheet asked when it opened; the tab asks when it's first shown.
        .task { _ = await controller.requestAuthorizationIfNeeded() }
    }
}

/// The tab's title and pinned field, or beside the floating card Saved's
/// layout: no title, the switch leading and the field in the trailing
/// corner, where Saved's sits, so swapping pages moves nothing in the bar.
private struct SearchTabChrome: ViewModifier {
    @Bindable var navigator: PickerNavigator
    @Binding var isPresented: Bool
    let besideCardSide: Binding<BesideCardSide>?

    func body(content: Content) -> some View {
        if let besideCardSide {
            content
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .containerBackground(.clear, for: .navigation)
                .searchable(text: $navigator.searchTerm, isPresented: $isPresented, prompt: SearchTab.prompt)
                .searchScopes($navigator.scope) {
                    ForEach(PickerScope.allCases) { Text($0.title).tag($0) }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        BesideCardSwitch(side: besideCardSide)
                    }
                }
        } else {
            content
                .navigationTitle("Search")
                // iOS 27 moved the search tab into the tab bar and its field up here,
                // hidden until a pull; iOS 26 keeps it at the bottom either way.
                .searchable(
                    text: $navigator.searchTerm, isPresented: $isPresented,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: SearchTab.prompt
                )
                .searchScopes($navigator.scope) {
                    ForEach(PickerScope.allCases) { Text($0.title).tag($0) }
                }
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

#Preview("No access") {
    NavigationStack {
        SearchNoAccess()
            .navigationTitle("Search")
    }
}
#endif
