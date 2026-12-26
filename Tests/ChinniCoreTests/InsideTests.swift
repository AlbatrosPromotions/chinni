#if DEBUG
import Testing

/// One side of the cube must be like the other. Any number of reasons, any sizes, small windows and large ones.
@Suite struct InsideTests {
    @Test func bothSidesOfAnOpenedPieceAreEven() throws {
        let ran = try AppRun.run(["--inside"])
        #expect(ran.status == 0 && ran.said.contains("even: "), "\(ran.said)")
    }
}
#endif
