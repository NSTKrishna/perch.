import Foundation
import Testing
@testable import NotchyCore

@Suite struct SkydiveTests {
    @Test func onlyLongFinishedTurnsAreWorthAJump() {
        #expect(Skydive.isWorthIt(.done, took: 30))
        #expect(!Skydive.isWorthIt(.done, took: 29))
        #expect(!Skydive.isWorthIt(.done, took: nil))
        #expect(!Skydive.isWorthIt(.stopped, took: 300))
        #expect(!Skydive.isWorthIt(.failed("no"), took: 300))
        #expect(!Skydive.isWorthIt(.waitingForApproval, took: 300))
    }

    @Test func tagSaysHowLongItTook() {
        #expect(Skydive.tag(took: 45.2) == "Done in 45s")
        #expect(Skydive.tag(took: 59.7) == "Done in 1m")
        #expect(Skydive.tag(took: 134) == "Done in 2m 14s")
        #expect(Skydive.tag(took: 3600) == "Done in 1h")
        #expect(Skydive.tag(took: 3900) == "Done in 1h 5m")
    }

    /// A turn whose start has left the end of the log that is read looks like a new one.
    @Test func keepsTheStartOfATurnThatOutgrewItsLog() {
        let start = Date(timeIntervalSince1970: 1000)
        var clock = TurnClock()
        clock.began("a", start: start, now: start + 1)
        clock.began("a", now: start + 39)
        #expect(clock.ended("a", at: start + 40) == 40)
        #expect(clock.ended("a", at: start + 50) == nil)
        // The next turn, whose start is known, has its own.
        clock.began("b", start: start)
        clock.began("b", start: start + 100)
        #expect(clock.ended("b", at: start + 105) == 5)
    }

    @Test func startsInsideTheNotchAndOnlyEverGoesDown() {
        #expect(SkydiveFlight.pose(at: 0) == SkydiveFlight.Pose())
        let depths = stride(from: 0, through: 7, by: 1.0 / 120).map { SkydiveFlight.pose(at: $0).depth }
        #expect(zip(depths, depths.dropFirst()).allSatisfy { $0 <= $1 + 1e-9 })
    }

    /// No jump in place, and none in speed except where it lets go.
    @Test func movesWithoutJerks() {
        let step = 1.0 / 240
        let poses = stride(from: 0, through: 7, by: step).map(SkydiveFlight.pose)
        for (a, b) in zip(poses, poses.dropFirst()) {
            #expect(abs(a.depth - b.depth) < 1.6)
            #expect(abs(a.drift - b.drift) < 0.3)
            #expect(abs(a.tilt - b.tilt) < 0.01)
        }
        let speeds = zip(poses, poses.dropFirst()).map { ($1.depth - $0.depth) / step }
        #expect(zip(speeds, speeds.dropFirst()).allSatisfy { abs($0 - $1) < 12 })
    }

    @Test func parachuteIsPackedUntilItOpensAndGoneOnceLanded() {
        #expect(SkydiveFlight.pose(at: SkydiveFlight.opens).canopy == 0)
        #expect(SkydiveFlight.pose(at: SkydiveFlight.opens + 0.25).canopy > 1)
        #expect(SkydiveFlight.pose(at: SkydiveFlight.lands).crumple == 0)
        let rest = SkydiveFlight.pose(at: SkydiveFlight.rests)
        #expect(rest.crumple == 1)
        #expect(rest.tilt == 0)
        #expect(abs(rest.tag - 1) < 0.001)
        #expect(SkydiveFlight.pose(at: SkydiveFlight.rests + 5).depth - rest.depth < 0.1)
    }
}
