//
//  SongQuickActions.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

/// The Mac search's buttons on the row under the pointer or the arrow keys,
/// so the common ways on from a song are a click rather than a right-click
/// away: Add to List, then Save (or, in Lists, Add to the list showing),
/// then Practise or Load, the row's own Return, last and filled.
struct SongQuickActions: View {
    /// A saved song's `Song` is looked up only once a button is pressed.
    let resolve: @MainActor () async -> Song?
    var saved: SavedSong?
    private var song: Song?
    /// The drop-down names the keys beside the buttons they press.
    var showsKeys = false

    @Environment(\.songPick) private var pick
    @Environment(\.macSongSearch) private var search
    @Environment(\.modelContext) private var modelContext
    @Environment(\.artworkGroundLook) private var look
    @Environment(\.listToast) private var toast

    init(song: Song, showsKeys: Bool = false) {
        self.song = song
        self.showsKeys = showsKeys
        resolve = { song }
    }

    init(saved: SavedSong, showsKeys: Bool = false, resolve: @escaping @MainActor () async -> Song?) {
        self.saved = saved
        self.showsKeys = showsKeys
        self.resolve = resolve
    }

    var body: some View {
        if let pick {
            // A search result can be a song that's already saved.
            let saved = saved ?? song.flatMap { SavedSong.find(song: $0, in: modelContext) }
            HStack(spacing: 6) {
                listMenu(pick, saved: saved)
                middle(pick, saved: saved)
                Button {
                    Task { if let song = await resolve() { pick.practise(song) } }
                } label: {
                    keyed(pick.verb, key: "\u{21A9}")
                }
                .buttonStyle(QuickButtonStyle(isPrimary: true))
                .help(pick.verb == "Load" ? "Load into the player, paused" : "Open in Practice")
            }
            .fixedSize()
        }
    }

    private func listMenu(_ pick: SongPick, saved: SavedSong?) -> some View {
        let save = saveForList(saved)
        return SavedListMenu(song: saved, save: save, lists: pick.lists) {
            pick.newList(save)
        } label: {
            Image(systemName: "text.badge.plus")
                .frame(width: 16)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(QuickButtonStyle(look: look))
        .outsideArtworkGround()
        .help("Add to List")
        .accessibilityLabel("Add to List")
    }

    @ViewBuilder
    private func middle(_ pick: SongPick, saved: SavedSong?) -> some View {
        if let list = pick.listTarget {
            if let saved, saved.isInList(list) {
                done("In \u{201C}\(list.name)\u{201D}")
            } else {
                Button {
                    PracticeList.add([saveForList(saved)()], to: list, in: modelContext)
                    toast?.show(ListToast.added(to: list))
                } label: {
                    Label("Add to \u{201C}\(list.name)\u{201D}", systemImage: "plus")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 180)
                }
                .buttonStyle(QuickButtonStyle())
            }
        } else if let song, saved == nil {
            Button {
                pick.save(song)
            } label: {
                keyed("Save", key: "\u{2325}\u{21A9}")
            }
            .buttonStyle(QuickButtonStyle())
            .help("Save without opening it")
        } else if let song, search?.wasSavedHere(song.id.rawValue) == true {
            done("Saved")
        }
    }

    private func done(_ title: String) -> some View {
        Label(title, systemImage: "checkmark")
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 4)
    }

    private func keyed(_ title: String, key: String) -> some View {
        HStack(spacing: 5) {
            Text(title)
            if showsKeys {
                Text(key).opacity(0.6).fontWeight(.regular)
            }
        }
    }

    private func saveForList(_ saved: SavedSong?) -> @MainActor () -> SavedSong {
        if let saved { return { saved } }
        let context = modelContext
        let song = song
        return { SavedSong.findOrSave(song: song!, in: context) }
    }
}

/// Glass-quiet capsules, and the primary filled: in the cover's text colour
/// over its colours, or a coral wash in the system look, where solid coral
/// would read as something switched on.
private struct QuickButtonStyle: ButtonStyle {
    var isPrimary = false
    /// For a menu's button, declared outside the ground for its items' sake:
    /// the capsule goes back inside with the label, or on a light Mac it's
    /// tinted black beside the others' pale ones.
    var look: ArtworkGroundLook?

    @Environment(\.groundForeground) private var groundForeground
    @Environment(\.onAccent) private var onAccent
    @Environment(\.isEnabled) private var isEnabled

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if let look {
            capsule(configuration).insideArtworkGround(look)
        } else {
            capsule(configuration)
        }
    }

    private func capsule(_ configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(isPrimary ? .semibold : .medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .foregroundStyle(foreground)
            .background(background, in: .capsule)
            .overlay {
                if !isPrimary { Capsule().strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
            }
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : isEnabled ? 1 : 0.4)
    }

    private var foreground: AnyShapeStyle {
        guard isPrimary else { return AnyShapeStyle(.primary) }
        return groundForeground == nil ? AnyShapeStyle(Color.accentText) : AnyShapeStyle(onAccent)
    }

    private var background: AnyShapeStyle {
        guard isPrimary else { return AnyShapeStyle(.primary.opacity(0.1)) }
        if let groundForeground { return AnyShapeStyle(groundForeground) }
        return AnyShapeStyle(Color.accentColor.opacity(0.16))
    }
}
#endif
