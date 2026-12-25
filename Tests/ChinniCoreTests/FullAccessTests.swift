import Foundation
import Testing
@testable import ChinniCore

@Suite struct FullAccessTests {
    @Test func oneMissingPlaceSaysNothing() throws {
        let s = try Sandbox(), gone = s.root.path + "/yoq/TCC.db", shut = try s.file("shut"), free = try s.file("free")
        chmod(shut.path, 0)
        defer { chmod(shut.path, 0o600) }
        #expect(FullAccess.look(at: [gone, free.path]) == .given)
        #expect(FullAccess.look(at: [gone, shut.path, free.path]) == .given)
        #expect(FullAccess.look(at: [gone, shut.path]) == .missing)
        // Where nothing can be known nobody is asked for anything.
        #expect(FullAccess.look(at: [gone]) == .unknown)
    }
}
