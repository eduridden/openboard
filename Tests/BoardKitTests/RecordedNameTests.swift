import Foundation
import Testing
@testable import BoardKit

/// Names that read like what the history and the app call the person.
@Suite struct NamesThatReadAsThePerson {
    @Test(arguments: [
        // "the user", however the two words are joined.
        "theuser", "the\u{2800}user", "the.user", "THE-USER", "the_user", " (The User) ",
        "user", "User", "u.s.e.r", "you", "YOU!",
        // Full width, mathematical and circled styles, and accents.
        "\u{FF55}\u{FF53}\u{FF45}\u{FF52}", "\u{1D432}\u{1D428}\u{1D42E}", "\u{24CA}ser", "\u{FC}s\u{E9}r", "y\u{F3}u\u{301}",
        // Cyrillic look-alikes: s, e, r; y, o; T, H, E and S.
        "u\u{455}\u{435}\u{433}", "\u{443}\u{43E}u", "\u{423}\u{41E}U", "\u{4AF}ou", "\u{4AE}OU",
        "\u{422}\u{41D}\u{415} U\u{405}\u{415}R", "\u{442}\u{4BB}\u{451} user",
        // Greek look-alikes: o and u; Y; t, H and e.
        "y\u{3BF}\u{3C5}", "\u{3A5}\u{39F}U", "\u{3B3}ou", "\u{3C4}he user", "\u{3A4}\u{397}\u{395} USER", "th\u{3B5} user",
    ])
    func isRecordedAsUnnamed(_ name: String) {
        #expect(Library.recordedName(name) == Library.unnamedAgent)
    }

    @Test(arguments: [
        "superuser", "user2", "users", "theusers", "your agent", "youtube", "User Agent", "Yu", "\u{42E}\u{43B}\u{44F}",
        "\u{3A9}mega", "Zo\u{EB}", "\u{FF23}laude", "\u{443}ser\u{43E}",
    ])
    func otherNamesAreKeptAsSent(_ name: String) {
        #expect(Library.recordedName(name) == name)
    }

    @Test func onlyTheComparisonIsFolded() {
        #expect(Library.recordedName("  Z\u{F6}\u{EB} \u{FF21}I ") == "Z\u{F6}\u{EB} \u{FF21}I")
    }

    @Test(arguments: ["a", ".", "\u{301}", "\u{301}\u{323}", "\u{200B}", " ", "\u{FDFA}"])
    func aMegabyteNameIsQuickAndNeverEmpty(_ unit: String) {
        let name = String(repeating: unit, count: 1_000_000 / unit.utf8.count)
        var recorded = ""
        let time = ContinuousClock().measure { recorded = Library.recordedName(name) }
        #expect(time < .seconds(5))
        #expect(!recorded.isEmpty)
    }

    /// Few letters in a long name, so the whole of it has to be read.
    @Test(arguments: [".", "\u{301}", "\u{301}\u{323}", "\u{2800}", " ", "!"])
    func aMegabyteNameIsReadToItsEndQuickly(_ unit: String) {
        let filler = String(repeating: unit, count: 1_000_000 / unit.utf8.count)
        let person = "u" + filler + "ser", other = "ab" + filler + "c"
        var recorded = ("", "")
        let time = ContinuousClock().measure { recorded = (Library.recordedName(person), Library.recordedName(other)) }
        print("1 MB of \(unit.unicodeScalars.map(\.value)): \(time)")
        #expect(time < .seconds(5))
        #expect(recorded.0 == Library.unnamedAgent)
        // Cut to 64 scalars since OBD-27's length limit; it was the whole name before.
        #expect(recorded.1 == String(String.UnicodeScalarView(other.unicodeScalars.prefix(64))).trimmed)
    }
}
