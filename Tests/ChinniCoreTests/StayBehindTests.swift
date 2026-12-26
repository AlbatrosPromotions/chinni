#if DEBUG
import Testing

/// Test copies run while somebody works on the same Mac. Each kind of window tries to come to the front and to take the keyboard, and none may.
@Suite struct StayBehindTests {
    /// As the app itself, and as the menu bar program, which macOS would let in front.
    @Test(arguments: [[], ["--bar"]]) func neverInFrontAndNeverTakesTheKeyboard(_ kind: [String]) throws {
        let ran = try AppRun.run(kind + ["--stay-behind"])
        #expect(ran.status == 0 && ran.said.contains("stayed behind"), "\(ran.status): \(ran.said)")
    }
}
#endif
