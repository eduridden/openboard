import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// The classes of scalar that draw blank and that `introduce` passed as they were.
private enum BlankClass: CaseIterable, Sendable {
    case privateUse, unassigned, objectReplacement, brailleBlank

    var scalar: Unicode.Scalar {
        switch self {
        case .privateUse: "\u{E000}"
        case .unassigned: "\u{378}"
        case .objectReplacement: "\u{FFFC}"
        case .brailleBlank: "\u{2800}"
        }
    }

    var category: Unicode.GeneralCategory {
        switch self {
        case .privateUse: .privateUse
        case .unassigned: .unassigned
        case .objectReplacement, .brailleBlank: .otherSymbol
        }
    }
}

@Suite struct BlankDrawingNames {
    private func recorded(_ name: String) -> String {
        var tools = Tools(store: Store(folder: FileManager.default.temporaryDirectory.appending(path: newID())))
        tools.introduce(name)
        return tools.agent
    }

    private func run(_ kind: BlankClass, _ count: Int) -> String {
        String(repeating: String(Character(kind.scalar)), count: count)
    }

    @Test(arguments: BlankClass.allCases)
    fileprivate func aRunBecomesOneSpace(_ kind: BlankClass) {
        #expect(kind.scalar.properties.generalCategory == kind.category)
        // Folded before the name is cut to 64 scalars, so what follows the blanks is kept.
        #expect(recorded("user\(run(kind, 70))x") == "user x")
        #expect(recorded("Claude\(run(kind, 1)) \(run(kind, 2))Code") == "Claude Code")
        #expect(recorded("\(run(kind, 3))agent\(run(kind, 3))") == "agent")
    }

    @Test(arguments: BlankClass.allCases)
    fileprivate func blanksAloneAreNoName(_ kind: BlankClass) {
        #expect(recorded(run(kind, 70)) == "unnamed agent")
    }

    @Test(arguments: BlankClass.allCases)
    fileprivate func thePersonIsStillRefused(_ kind: BlankClass) {
        #expect(recorded("u\(run(kind, 1))ser") == "unnamed agent")
    }
}
