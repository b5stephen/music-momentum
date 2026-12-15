//
//  MacWindow.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// The Mac window: Saved as a translucent sidebar beside Practice, both over
/// the cover's mesh. Below `sidebarWidth` of room the sidebar collapses and
/// slides over Practice with a dim instead of squeezing it.
struct MacWindow: View {
    let controller: PlaybackController
    /// Stands in for a loaded song; see `SampleSong`.
    var sampleTrack: PracticeView.Track?
    @Binding var palette: ArtworkPalette?

    @Environment(\.modelContext) private var modelContext
    @Environment(MiniPlayerSwitch.self) private var miniPlayer
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var isWide = true
    @State private var sidebarOver: Bool
    @State private var search = MacSongSearch()
    @SceneStorage("mainWindowMode") private var mode: MainWindowMode = .practice
    @SceneStorage("playerExpanded") private var playerExpanded = false
    /// A preview has no window to put the background in.
    private let paintsWindow: Bool

    /// Wide enough to keep Practice's own wide layout beside the sidebar.
    nonisolated static var wideWidth: CGFloat { 1180 }
    nonisolated static var minWindowSize: CGSize { CGSize(width: 720, height: 500) }
    static let sidebarWidth: CGFloat = 272

    init(
        controller: PlaybackController,
        sampleTrack: PracticeView.Track? = nil,
        palette: Binding<ArtworkPalette?>,
        sidebarOver: Bool = false,
        paintsWindow: Bool = true
    ) {
        self.paintsWindow = paintsWindow
        self.controller = controller
        self.sampleTrack = sampleTrack
        _palette = palette
        _sidebarOver = State(initialValue: sidebarOver)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            switch mode {
            case .practice:
                practice
            case .lists:
                ListsView(controller: controller, sampleTrack: sampleTrack, playerExpanded: $playerExpanded)
                    .toolbar { sharedToolbar }
            }
        }
        .overlay(alignment: .topTrailing) { quickResults }
        .macSearchPicking(search)
        // Lists keeps the system look; only its player bar takes the cover.
        .modifier(ArtworkGround(
            palette: mode == .practice ? palette : nil,
            isPlaying: controller.isPlaying,
            paintsWindow: paintsWindow,
            fadesOut: mode == .practice
        ))
        .frame(minWidth: Self.minWindowSize.width, minHeight: Self.minWindowSize.height)
        .environment(\.showMainWindowMode, .init { show($0) })
        .onAppear { [search] in
            TextFieldFocus.install()
            PlaybackKeys.install()
            PlaybackKeys.searchPage = { [weak search] key in search?.showsPage == true && search?.handle(key) == true }
            miniPlayer.showMode = { show($0) }
            search.load = { song in Task { await controller.select(song: song) } }
            search.saveSong = { [modelContext] song in _ = SavedSong.findOrSave(song: song, in: modelContext) }
            search.authorize = { Task { _ = await controller.requestAuthorizationIfNeeded() } }
        }
        .onChange(of: mode, initial: true) { _, mode in
            if search.isQuickOpen || search.showsPage { search.close() }
            search.mode = mode
        }
        .background(WindowAccessor {
            miniPlayer.mainWindow = $0
            PlaybackKeys.searchWindow = $0
        })
        .onGeometryChange(for: Bool.self) { $0.size.width >= Self.wideWidth } action: { wide in
            isWide = wide
            columns = wide ? .all : .detailOnly
            if wide { sidebarOver = false }
        }
        // A narrow window has no room for a column. The toolbar's toggle and
        // View > Show Sidebar both ask for one, and are answered with the
        // overlay instead.
        .onChange(of: columns) { _, columns in
            guard !isWide, columns != .detailOnly else { return }
            self.columns = .detailOnly
            setSidebarOver(!sidebarOver)
        }
        .focusedSceneValue(
            \.windowActions,
            WindowActions(
                focusSearch: { findSong() },
                mode: mode,
                showMode: { show($0) },
                playerExpanded: playerExpanded,
                togglePlayer: { withAnimation(.snappy) { playerExpanded.toggle() } }
            )
        )
    }

    /// Over everything but the toolbar, with a click outside closing it, as
    /// a menu's does.
    @ViewBuilder
    private var quickResults: some View {
        if search.isQuickOpen {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { search.close() }
                    .accessibilityHidden(true)
                QuickResultsView(search: search)
                    .environment(\.onAccent, mode == .practice ? palette?.background ?? .onAccent : .onAccent)
                    .padding(.top, 6)
                    .padding(.trailing, 12)
            }
        }
    }

    @ViewBuilder
    private var practice: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebar
                // A shade darker than the mesh behind it; with no cover
                // colours the system's own sidebar look stands.
                .background { if palette != nil { Color.black.opacity(0.22) } }
                .navigationSplitViewColumnWidth(Self.sidebarWidth)
        } detail: {
            // Kept, hidden, under the search page, so a song being worked
            // on is just as it was left.
            ZStack {
                PracticeView(
                    controller: controller,
                    previewTrack: sampleTrack,
                    savedIsBeside: true,
                    paintsGround: false,
                    onFindSong: { findSong() }
                )
                .opacity(search.showsPage ? 0 : 1)
                .allowsHitTesting(!search.showsPage)
                .accessibilityHidden(search.showsPage)
                if search.showsPage {
                    MacSearchPage(search: search, shade: palette?.searchShade) {
                        if let song = controller.selectedSong {
                            LoadedSongStrip(
                                title: song.title,
                                artist: song.artistName,
                                artwork: song.artwork,
                                percent: Int((controller.playbackRate * 100).rounded()),
                                isPlaying: controller.isPlaying,
                                errorMessage: controller.errorMessage,
                                playPause: { controller.togglePlayPause() }
                            )
                        }
                    }
                    .environment(\.onAccent, palette?.background ?? .onAccent)
                }
            }
            .toolbar { sharedToolbar }
            .toolbar(removing: .title)
        }

        if sidebarOver {
            Color.black.opacity(0.32)
                .contentShape(.rect)
                .onTapGesture { setSidebarOver(false) }
                .transition(.opacity)
                .accessibilityLabel("Close sidebar")
                .accessibilityAddTraits(.isButton)

            sidebar
                .frame(width: Self.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background {
                    // Over Practice it needs to be solid enough to read
                    // against: the cover's dark shade, mostly opaque.
                    if let palette {
                        Rectangle().fill(.ultraThinMaterial)
                            .overlay { palette.background.opacity(0.86) }
                    } else {
                        Rectangle().fill(.regularMaterial)
                    }
                }
                .overlay(alignment: .trailing) {
                    Rectangle().fill(.primary.opacity(0.08)).frame(width: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 30, x: 12)
                .transition(.move(edge: .leading))
        }
    }

    private var sidebar: some View {
        SavedSidebarView(controller: controller, previewCurrentID: sampleTrack?.id) {
            findSong()
        }
    }

    /// The mini player is a third way to show the app, so it sits in the
    /// mode switch rather than among the screen's own actions; choosing it
    /// swaps windows and leaves `mode` as it was.
    private enum DisplayChoice: Hashable {
        case mode(MainWindowMode)
        case mini
    }

    @ToolbarContentBuilder
    private var sharedToolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("View", selection: Binding<DisplayChoice>(
                get: { .mode(mode) },
                set: { choice in
                    switch choice {
                    case .mode(let mode): show(mode)
                    case .mini: miniPlayer.toggle(open: openWindow, dismiss: dismissWindow)
                    }
                }
            )) {
                Label("Practice", systemImage: "dial.medium")
                    .help("Practice (\u{2318}1)")
                    .tag(DisplayChoice.mode(.practice))
                Label("Lists", systemImage: "list.bullet")
                    .help("Lists (\u{2318}2)")
                    .tag(DisplayChoice.mode(.lists))
                Label("Mini Player", systemImage: "pip")
                    .help("Mini Player (\u{2318}3)")
                    .tag(DisplayChoice.mini)
                    .disabled(sampleTrack == nil && controller.selectedSong == nil)
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
            .fixedSize()
        }
        ToolbarItem(placement: .primaryAction) {
            MacSearchField(search: search, text: search.term)
                .frame(width: 240)
                .help("Find a song in Saved, your library or Apple Music (\u{2318}F)")
        }
    }

    private func show(_ mode: MainWindowMode) {
        sidebarOver = false
        self.mode = mode
    }

    private func setSidebarOver(_ over: Bool) {
        withAnimation(.snappy(duration: 0.25)) { sidebarOver = over }
    }

    /// ⌘F, the sidebar's +, and Practice's Choose a Song.
    private func findSong() {
        sidebarOver = false
        Task {
            if await controller.requestAuthorizationIfNeeded() { search.focus() }
        }
    }
}

// MARK: - Previews

private let previewPalette = ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45))

private let previewTrack = PracticeView.Track(
    id: "2", title: "Slow Burn Avenue", artistName: "The Kettle Lines",
    palette: previewPalette
)

@MainActor
private func previewWindow(
    track: PracticeView.Track?,
    sidebarOver: Bool = false,
    resuming: LastLoadedSong.Stored? = nil
) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    SavedSong.save(songID: "1", title: "Harbour Lights", artistName: "Mara Ellis", artworkData: nil, speed: 0.75, in: context)
    SavedSong.save(songID: "2", title: "Slow Burn Avenue", artistName: "The Kettle Lines", artworkData: nil, speed: 0.6, in: context)
    SavedSong.save(songID: "3", title: "Paper Moons", artistName: "June Okafor", artworkData: nil, speed: 0.8, in: context)
    SavedSong.save(songID: "4", title: "Night Ferry", artistName: "Low Tide Club", artworkData: nil, speed: 0.7, in: context)
    SavedSong.save(songID: "5", title: "Copper Wire", artistName: "Ada & the Static", artworkData: nil, speed: 0.65, in: context)
    let controller = PlaybackController()
    controller.playbackRate = 0.6
    #if DEBUG
    if let resuming { controller.showResuming(resuming) }
    #endif
    return PreviewWindow(controller: controller, track: track, sidebarOver: sidebarOver)
        .environment(MiniPlayerSwitch())
        .modelContainer(container)
}

private struct PreviewWindow: View {
    let controller: PlaybackController
    let track: PracticeView.Track?
    let sidebarOver: Bool
    @State private var palette: ArtworkPalette?

    init(controller: PlaybackController, track: PracticeView.Track?, sidebarOver: Bool) {
        self.controller = controller
        self.track = track
        self.sidebarOver = sidebarOver
        _palette = State(initialValue: track?.palette)
    }

    var body: some View {
        MacWindow(
            controller: controller, sampleTrack: track, palette: $palette,
            sidebarOver: sidebarOver, paintsWindow: false
        )
    }
}

#Preview("Wide window", traits: .fixedLayout(width: 1280, height: 820)) {
    previewWindow(track: previewTrack)
}

#Preview("Compact window", traits: .fixedLayout(width: 900, height: 700)) {
    previewWindow(track: previewTrack)
}

#Preview("Compact, sidebar over", traits: .fixedLayout(width: 900, height: 700)) {
    previewWindow(track: previewTrack, sidebarOver: true)
}

#Preview("Smallest window", traits: .fixedLayout(width: 720, height: 500)) {
    previewWindow(track: previewTrack)
}

#Preview("No song", traits: .fixedLayout(width: 1280, height: 820)) {
    previewWindow(track: nil)
}

#Preview("Restoring", traits: .fixedLayout(width: 1280, height: 820)) {
    previewWindow(track: nil, resuming: .init(
        songID: "4", title: "Night Ferry", artistName: "Low Tide Club",
        ground: ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45)).ground
    ))
}
#endif
