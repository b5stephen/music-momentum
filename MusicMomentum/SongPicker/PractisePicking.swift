//
//  PractisePicking.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

extension View {
    /// Makes a pick load the song, saving it first if the person asked to,
    /// and then `onPractise` (which switches to Practice). Choosing never
    /// starts playback. Goes outside the picker's stack.
    func practisePicking(controller: PlaybackController, onPractise: @escaping () -> Void) -> some View {
        modifier(PractisePicking(controller: controller, onPractise: onPractise))
    }
}

private struct PractisePicking: ViewModifier {
    let controller: PlaybackController
    let onPractise: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.openURL) private var openURL
    @AppStorage(TapChoice.storageKey) private var tapChoice = TapChoice.practise
    @State private var asking: Song?
    @Query(sort: [SortDescriptor(\PracticeList.sortOrder), SortDescriptor(\PracticeList.createdAt)])
    private var lists: [PracticeList]
    @State private var listPrompt: ListPrompt?
    @State private var savingToNewList: (@MainActor () -> SavedSong)?

    func body(content: Content) -> some View {
        content
            .environment(\.songPick, SongPick(
                choose: choose, practise: practise, saveAndPractise: saveAndPractise,
                lists: lists, newList: { save in savingToNewList = save; listPrompt = .create() }
            ))
            .listPrompts($listPrompt) { list, _ in
                if let save = savingToNewList { PracticeList.add([save()], to: list, in: modelContext) }
                savingToNewList = nil
            }
            .sheet(item: $asking) { song in
                SongCard(
                    title: song.title,
                    artistName: song.artistName,
                    facts: SongCard.facts(album: song.albumTitle, duration: song.duration),
                    artwork: song.artwork,
                    songID: song.id.rawValue,
                    isSaved: SavedSong.find(song: song, in: modelContext) != nil,
                    practise: { asking = nil; practise(song) },
                    saveAndPractise: { asking = nil; saveAndPractise(song) },
                    filing: .init(
                        find: { SavedSong.find(song: song, in: modelContext) },
                        save: { SavedSong.findOrSave(song: song, in: modelContext) }
                    ),
                    browse: navigator.map { navigator in
                        SongCard.Browse(
                            album: { await navigator.goToAlbum(of: song) },
                            artist: { await navigator.goToArtist(of: song) },
                            music: {
                                if let url = try? await navigator.musicURL(for: song) { openURL(url) }
                            }
                        )
                    }
                )
            }
    }

    private func choose(_ song: Song) {
        switch tapChoice {
        case .practise: practise(song)
        case .saveAndPractise: saveAndPractise(song)
        case .ask: asking = song
        }
    }

    private func practise(_ song: Song) {
        Task { await controller.select(song: song) }
        onPractise()
    }

    private func saveAndPractise(_ song: Song) {
        SavedSong.add(song: song, in: modelContext)
        practise(song)
    }
}

/// Ask Each Time's question: the song, its two ways into Practice, filing it
/// in a list (which stays on the card, since filing isn't choosing), and
/// where it can be browsed from. A saved song has only Practise, which is all
/// Save & Practise would do for it. Nothing here is coral: two tinted
/// buttons and three coral links made the card all accent, and the
/// call-to-action style's padding wrapped Save & Practise onto two lines.
/// Takes plain values, since `Song` has no public initialiser to preview with.
private struct SongCard: View {
    struct Browse {
        var album: @MainActor () async -> Void
        var artist: @MainActor () async -> Void
        var music: @MainActor () async -> Void
    }

    /// Looked up on each render: the song is saved the first time it's added
    /// to a list, and the menu's ticks have to follow.
    struct Filing {
        var find: @MainActor () -> SavedSong?
        var save: @MainActor () -> SavedSong
    }

    let title: String
    let artistName: String
    let facts: String
    var artwork: Artwork?
    let songID: String
    let isSaved: Bool
    let practise: () -> Void
    let saveAndPractise: () -> Void
    let filing: Filing
    /// `nil` outside a picker, where there's no stack to push onto.
    var browse: Browse?

    @Environment(\.dismiss) private var dismiss
    /// Measured, so the sheet fits the card at any text size; a fixed
    /// height cut off Open in Music.
    @State private var height: CGFloat = 330
    @Query(sort: [SortDescriptor(\PracticeList.sortOrder), SortDescriptor(\PracticeList.createdAt)])
    private var lists: [PracticeList]
    @State private var listPrompt: ListPrompt?
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                CoverArt(artwork: artwork, songID: songID, side: 72, radius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(artistName)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 10) {
                CardButton(title: "Practise", systemImage: "guitars", action: practise)
                if !isSaved {
                    CardButton(title: "Save & Practise", systemImage: "bookmark", action: saveAndPractise)
                }
            }

            VStack(spacing: 0) {
                let saved = filing.find()
                let names = lists.filter { saved?.isInList($0) ?? false }.map(\.name)
                SavedListMenu(song: saved, save: filing.save, lists: lists) {
                    listPrompt = .create()
                } label: {
                    CardRow(
                        title: "Add to List", systemImage: names.isEmpty ? "folder.badge.plus" : "folder",
                        accessory: "chevron.up.chevron.down"
                    ) {
                        ListNames(names: names)
                    }
                    .animation(.default, value: names)
                }
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                if let browse {
                    Divider()
                    CardLink(title: "Go to Album", systemImage: "square.stack", chevron: true) {
                        leave(for: browse.album)
                    }
                    Divider()
                    CardLink(title: "Go to Artist", systemImage: "music.microphone", chevron: true) {
                        leave(for: browse.artist)
                    }
                    Divider()
                    CardLink(title: "Open in Music", systemImage: "arrow.up.forward.app", chevron: false) {
                        Task { await browse.music() }
                    }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 8)
        .fixedSize(horizontal: false, vertical: true)
        // Rounded up: at some heights a fractional measurement fed back
        // through the detent and the sheet gave up and filled the screen.
        .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { height = $0 }
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .listPrompts($listPrompt) { list, _ in
            PracticeList.add([filing.save()], to: list, in: modelContext)
        }
    }

    static func facts(album: String?, duration: TimeInterval?) -> String {
        var parts: [String] = []
        if let album { parts.append(album) }
        if let duration {
            parts.append(Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
        }
        return parts.joined(separator: " · ")
    }

    private func leave(for go: @escaping @MainActor () async -> Void) {
        dismiss()
        Task { await go() }
    }
}

/// A neutral capsule, as Practice's nudges and cues are: neither action is
/// the one to shout about.
private struct CardButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(.fill.tertiary, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct CardLink: View {
    let title: String
    let systemImage: String
    let chevron: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CardRow(title: title, systemImage: systemImage, accessory: chevron ? "chevron.forward" : nil)
        }
        .buttonStyle(.plain)
    }
}

/// Add to List's trailing mark is the pop-up menu's, so it doesn't read as
/// another row that pushes a page. Its value is the confirmation that a pick
/// landed: the menu closes on the tap, so its tick is never seen.
private struct CardRow<Value: View>: View {
    let title: String
    let systemImage: String
    let accessory: String?
    @ViewBuilder var value: () -> Value

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            Text(title)
                .layoutPriority(1)
            Spacer(minLength: 8)
            value()
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let accessory {
                Image(systemName: accessory)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}

extension CardRow where Value == EmptyView {
    init(title: String, systemImage: String, accessory: String?) {
        self.init(title: title, systemImage: systemImage, accessory: accessory) { EmptyView() }
    }
}

/// Never wraps, so the card keeps its height: two names fall back to a
/// count when they don't fit, and one long name is cut short.
private struct ListNames: View {
    let names: [String]

    var body: some View {
        switch names.count {
        case 0:
            EmptyView()
        case 1:
            Text(names[0])
        case 2:
            ViewThatFits(in: .horizontal) {
                Text(names.joined(separator: ", "))
                Text("2 Lists")
            }
        default:
            Text("\(names.count) Lists")
        }
    }
}

// MARK: - Previews

#Preview("Ask each time") {
    cardPreview(isSaved: false, inLists: [])
}

#Preview("In one list") {
    cardPreview(isSaved: true, inLists: ["Blues"])
}

#Preview("In two lists") {
    cardPreview(isSaved: true, inLists: ["Acoustic", "Blues"])
}

#Preview("In three lists") {
    cardPreview(isSaved: true, inLists: ["Acoustic", "Blues", "Warm-ups"])
}

@MainActor
private func cardPreview(isSaved: Bool, inLists: [String]) -> some View {
    let container = try! AppSchema.inMemoryContainer()
    let context = container.mainContext
    let save: @MainActor () -> SavedSong = {
        SavedSong.find(songID: "1", in: context)
            ?? SavedSong.save(songID: "1", title: "Little Wing", artistName: "Jimi Hendrix", artworkData: nil, speed: 1, in: context)
    }
    for name in ["Acoustic", "Blues", "Warm-ups"] {
        let list = PracticeList.create(name: name, in: context)
        if inLists.contains(name) { PracticeList.add([save()], to: list, in: context) }
    }
    if isSaved { _ = save() }
    return Color.clear
        .sheet(isPresented: .constant(true)) {
            SongCard(
                title: "Little Wing", artistName: "Jimi Hendrix",
                facts: SongCard.facts(album: "Axis: Bold as Love", duration: 145),
                songID: "1", isSaved: isSaved, practise: {}, saveAndPractise: {},
                filing: .init(find: { SavedSong.find(songID: "1", in: context) }, save: save),
                browse: .init(album: {}, artist: {}, music: {})
            )
        }
        .modelContainer(container)
}
