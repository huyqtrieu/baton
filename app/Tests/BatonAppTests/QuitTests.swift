import Testing

@testable import Baton

@MainActor
struct QuitTests {
    @Test func quittingWithAWindowOpenStaysInTheMenuBar() {
        #expect(AppDelegate.answer(forGood: false, bySystem: false, hasWindow: true) == .toMenuBar)
    }

    @Test func nothingHoldsUpARealQuit() {
        #expect(AppDelegate.answer(forGood: true, bySystem: false, hasWindow: true) == .now)
        #expect(AppDelegate.answer(forGood: false, bySystem: true, hasWindow: true) == .now)
        #expect(AppDelegate.answer(forGood: false, bySystem: false, hasWindow: false) == .now)
    }
}
