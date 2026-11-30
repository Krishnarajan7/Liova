@testable import LiovaUI
import SwiftUI
import Testing

@MainActor
@Test func withoutAnimationRunsBodySynchronously() {
    var ran = false
    Motion.withoutAnimation { ran = true }
    #expect(ran)
}

@Test func springsBecomeAShortEaseUnderReduceMotion() {
    let spring = Motion.spring(response: 0.36, dampingFraction: 0.8, reduceMotion: false)
    #expect(spring == Animation.spring(response: 0.36, dampingFraction: 0.8))
    #expect(Motion.spring(response: 0.36, dampingFraction: 0.8, reduceMotion: true) == Motion.reduced)
    // Every spring becomes the same ease, whatever its bounce.
    #expect(Motion.spring(response: 0.9, dampingFraction: 0.5, reduceMotion: true) == Motion.reduced)
}

@Test func nothingChangesSizeUnderReduceMotion() {
    #expect(Motion.scale(0.6, reduceMotion: false) == 0.6)
    #expect(Motion.scale(0.6, reduceMotion: true) == 1)
    #expect(Motion.scale(1.4, reduceMotion: true) == 1)
}
