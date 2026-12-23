import Foundation
import Testing
@testable import BoardKit

/// Rule S1. Temporary folders only; the real board is never touched.
@Suite struct SampleGuardTests {
    private let sample = SampleGuard.sampleBundleID

    private func temp() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "sg-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.resolvingSymlinksInPath()
    }

    private func verdict(_ env: String?, real: URL, bundle: String? = SampleGuard.sampleBundleID) -> SampleGuard.Verdict {
        SampleGuard.check(bundleID: bundle, dataFolder: env, realFolder: real)
    }

    @Test func unsetOrEmptyIsRefused() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        for value in [nil, "", "   ", "\n"] as [String?] {
            #expect(!verdict(value, real: real).isAllowed)
        }
    }

    @Test func realFolderParentAndChildAreRefused() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        #expect(!verdict(real.path, real: real).isAllowed)
        #expect(!verdict(real.path + "/", real: real).isAllowed)
        #expect(!verdict(root.path, real: real).isAllowed)
        #expect(!verdict("/", real: real).isAllowed)
        #expect(!verdict(real.appending(path: "Images").path, real: real).isAllowed)
        #expect(!verdict(real.appending(path: "a/b/c").path, real: real).isAllowed)
        #expect(!verdict(real.appending(path: "x/../Images").path, real: real).isAllowed)
    }

    @Test func notYetExistingRealFolderIsStillGuarded() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Missing Real", directoryHint: .isDirectory)
        #expect(!verdict(real.path, real: real).isAllowed)
        #expect(!verdict(real.appending(path: "sub").path, real: real).isAllowed)
    }

    @Test func symlinksDoNotGetPast() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = root.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(!verdict(link.path, real: real).isAllowed)
        #expect(!verdict(link.appending(path: "Images").path, real: real).isAllowed)
        // And the other way: the real folder is reached through a link.
        let linkedReal = root.appending(path: "linkedReal")
        try FileManager.default.createSymbolicLink(at: linkedReal, withDestinationURL: real)
        #expect(!verdict(real.path, real: linkedReal).isAllowed)
    }

    @Test func aLinkInsideTheSampleFolderDoesNotGetPast() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real.appending(path: "Images"), withIntermediateDirectories: true)
        let folder = root.appending(path: "Sample", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(verdict(folder.path, real: real).isAllowed)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "Images"),
                                                   withDestinationURL: real.appending(path: "Images"))
        #expect(!verdict(folder.path, real: real).isAllowed)
    }

    @Test func letterCaseDoesNotGetPast() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real Board", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let shouted = root.path + "/REAL BOARD"
        #expect(!verdict(shouted, real: real).isAllowed)
        #expect(!verdict(shouted + "/images", real: real).isAllowed)
    }

    @Test func siblingWithSharedPrefixIsAllowed() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        #expect(verdict(root.appending(path: "Real Sample").path, real: real).isAllowed)
        #expect(verdict(root.appending(path: "Other").path, real: real).isAllowed)
    }

    @Test func relativePathIsResolvedAgainstCurrentDirectory() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let refused = SampleGuard.check(bundleID: sample, dataFolder: "Real", realFolder: real, currentDirectory: root)
        #expect(!refused.isAllowed)
        let allowed = SampleGuard.check(bundleID: sample, dataFolder: "Sample", realFolder: real, currentDirectory: root)
        #expect(allowed.isAllowed)
    }

    @Test func otherBundleIsNotAffected() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        #expect(verdict(nil, real: real, bundle: "local.openboard.native").isAllowed)
        #expect(verdict(real.path, real: real, bundle: nil).isAllowed)
    }

    @Test func refusalMessageIsPlainAndHoldsNoPath() throws {
        let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appending(path: "Real", directoryHint: .isDirectory)
        guard case .refused(let message) = verdict(real.path, real: real) else { Issue.record("expected refusal"); return }
        #expect(!message.contains(root.path))
    }
}
