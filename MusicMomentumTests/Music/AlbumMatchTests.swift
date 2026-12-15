//
//  AlbumMatchTests.swift
//  MusicMomentumTests
//

import Testing
@testable import MusicMomentum

@Suite("Album match")
struct AlbumMatchTests {
    @Test("Picks the album among a recording's releases")
    func picksAlbum() {
        #expect(AlbumMatch.index(of: "The Essential Toto", in: ["Pub Songs", "Toto IV", "The Essential Toto"]) == 2)
    }

    @Test("No release on the album is no match")
    func noMatch() {
        #expect(AlbumMatch.index(of: "The Essential Toto", in: ["Toto IV", nil, "The Essential Journey"]) == nil)
        #expect(AlbumMatch.index(of: "The Essential Toto", in: []) == nil)
    }

    @Test("Case, accents and curly apostrophes don't matter")
    func folding() {
        #expect(AlbumMatch.index(of: "Verano Éxitos", in: ["verano exitos"]) == 0)
        #expect(AlbumMatch.index(of: "Don't Look Back", in: ["Don\u{2019}t Look Back"]) == 0)
    }

    @Test("Another edition will do, but the same one wins")
    func editions() {
        #expect(AlbumMatch.index(of: "Toto IV", in: ["Pub Songs", "Toto IV (Remastered) [Deluxe]"]) == 1)
        #expect(AlbumMatch.index(of: "Toto IV", in: ["Toto IV (Remastered)", "Toto IV"]) == 1)
        #expect(AlbumMatch.index(of: "Africa", in: ["Africa - Single"]) == 0)
    }

    @Test("A title all in brackets is compared whole")
    func bracketedTitle() {
        #expect(AlbumMatch.index(of: "(Untitled)", in: ["(Other)"]) == nil)
        #expect(AlbumMatch.index(of: "", in: [""]) == nil)
    }
}
