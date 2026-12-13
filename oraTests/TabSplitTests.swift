import CoreGraphics
import Foundation
@testable import Ora
import Testing

struct TabSplitTests {
    private let left = UUID()
    private let right = UUID()
    private let outside = UUID()

    private func makeSplit() throws -> TabSplit {
        try #require(TabSplit(leftID: left, rightID: right))
    }

    @Test func startingFocusesTheNewTabOnTheRight() throws {
        let split = try makeSplit()
        #expect(split.leftID == left)
        #expect(split.rightID == right)
        #expect(split.focusedID == right)
        #expect(split.fraction == 0.5)
    }

    @Test func aTabCannotBeSplitWithItself() {
        #expect(TabSplit(leftID: left, rightID: left) == nil)
    }

    @Test func activatingTheOtherPaneMovesFocusAndKeepsTheSplit() throws {
        var split = try makeSplit()
        split.fraction = 0.3

        let focusedLeft = try #require(split.activeTabChanged(to: left))

        #expect(focusedLeft.focusedID == left)
        #expect(focusedLeft.leftID == left)
        #expect(focusedLeft.rightID == right)
        #expect(focusedLeft.fraction == 0.3)
    }

    @Test func switchingToATabOutsideTheSplitEndsIt() throws {
        let split = try makeSplit()
        #expect(split.activeTabChanged(to: outside) == nil)
    }

    @Test func havingNoActiveTabEndsTheSplit() throws {
        let split = try makeSplit()
        #expect(split.activeTabChanged(to: nil) == nil)
    }

    @Test func closingEitherSplitTabEndsTheSplit() throws {
        let split = try makeSplit()
        #expect(split.removingTab(left) == nil)
        #expect(split.removingTab(right) == nil)
    }

    @Test func closingAnotherTabKeepsTheSplit() throws {
        let split = try makeSplit()
        #expect(split.removingTab(outside) == split)
    }

    @Test func onlyMovesBetweenTheTwoPanesAreFocusChanges() throws {
        let split = try makeSplit()
        #expect(split.isFocusChange(from: left, to: right))
        #expect(split.isFocusChange(from: right, to: left))
        #expect(!split.isFocusChange(from: left, to: outside))
        #expect(!split.isFocusChange(from: outside, to: left))
        #expect(!split.isFocusChange(from: nil, to: left))
    }

    @Test func eachPaneKeepsTheMinimumWidth() {
        let width: CGFloat = 1600
        let minimum = TabSplit.minimumPaneWidth / width
        #expect(TabSplit.clampedFraction(0.05, width: width) == minimum)
        #expect(TabSplit.clampedFraction(0.95, width: width) == 1 - minimum)
        #expect(TabSplit.clampedFraction(0.4, width: width) == 0.4)
    }

    @Test func aWindowTooNarrowForTwoMinimumPanesSplitsInHalf() {
        #expect(TabSplit.minimumFraction(forWidth: 500) == 0.5)
        #expect(TabSplit.clampedFraction(0.2, width: 500) == 0.5)
        #expect(TabSplit.clampedFraction(0.8, width: 500) == 0.5)
    }

    @Test func aMissingWidthOrInvalidFractionFallsBackToHalf() {
        #expect(TabSplit.minimumFraction(forWidth: 0) == 0.5)
        #expect(TabSplit.clampedFraction(.nan, width: 1200) == 0.5)
    }
}
