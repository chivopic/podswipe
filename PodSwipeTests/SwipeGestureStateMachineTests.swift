import XCTest
@testable import PodSwipe

final class SwipeGestureStateMachineTests: XCTestCase {
    func testBoundaryClampingAtZeroAndFullVolume() {
        var machine = SwipeGestureStateMachine()

        let lowOutcome = machine.activate(currentVolume: 0.0, now: 10.0)
        XCTAssertEqual(lowOutcome, .needsRebound(target: 0.20, originalVolume: 0.0))
        XCTAssertEqual(machine.baselineVolume, 0.20, accuracy: 0.0001)
        XCTAssertTrue(machine.isRebounding)

        // Arrival at clamped target clears rebound suppression without triggering a seek
        let arrivedLow = machine.processVolumeChange(newVolume: 0.20, now: 10.08)
        XCTAssertEqual(arrivedLow, .ignored(.reboundCompleted(target: 0.20)))
        XCTAssertFalse(machine.isRebounding)

        let highOutcome = machine.activate(currentVolume: 1.0, now: 20.0)
        XCTAssertEqual(highOutcome, .needsRebound(target: 0.80, originalVolume: 1.0))
        XCTAssertEqual(machine.baselineVolume, 0.80, accuracy: 0.0001)

        let safeOutcome = machine.activate(currentVolume: 0.5, now: 30.0)
        XCTAssertEqual(safeOutcome, .ready(baseline: 0.5))
        XCTAssertFalse(machine.isRebounding)
    }

    func testReboundSuppressionPreventsSelfTriggerLoop() {
        var machine = SwipeGestureStateMachine()
        machine.activate(currentVolume: 0.5, now: 100.0)

        // User swipes up: 0.5 -> 0.5625
        let first = machine.processVolumeChange(newVolume: 0.5625, now: 101.0)
        guard case .seek(let action) = first else {
            return XCTFail("Expected seek event, got \(first)")
        }
        XCTAssertEqual(action.direction, .forward)
        XCTAssertEqual(action.deltaSeconds, 15)
        XCTAssertEqual(action.reboundTarget, 0.5, accuracy: 0.0001)

        // Intermediate KVO step during rebound inside 250ms suppression window
        let intermediate = machine.processVolumeChange(newVolume: 0.53125, now: 101.08)
        XCTAssertEqual(intermediate, .ignored(.reboundSuppressed(current: 0.53125, target: 0.5)))

        // Final rebound arrival back at baseline 0.5 must NOT trigger a downward seek!
        let arrival = machine.processVolumeChange(newVolume: 0.5, now: 101.14)
        XCTAssertEqual(arrival, .ignored(.reboundCompleted(target: 0.5)))
        XCTAssertFalse(machine.isRebounding)
    }

    func testConsecutiveSwipeAccelerationAndWindowReset() {
        var machine = SwipeGestureStateMachine(
            config: GestureConfig(accelerationSteps: [15, 30, 60, 120], accelerationWindow: 1.8)
        )
        machine.activate(currentVolume: 0.5, now: 0.0)

        let expectedSteps: [TimeInterval] = [15, 30, 60, 120, 120]
        var now: TimeInterval = 1.0

        for (idx, expected) in expectedSteps.enumerated() {
            let event = machine.processVolumeChange(newVolume: 0.5625, now: now)
            guard case .seek(let action) = event else {
                return XCTFail("Swipe \(idx + 1) expected seek, got \(event)")
            }
            XCTAssertEqual(action.deltaSeconds, expected, "Swipe \(idx + 1) mismatch")
            XCTAssertEqual(action.streakCount, idx + 1)

            // Rebound finishes
            _ = machine.processVolumeChange(newVolume: 0.5, now: now + 0.08)
            now += 0.6 // within 1.8s acceleration window
        }

        // Wait longer than 1.8s window -> resets to tier 1 (15s)
        let afterWindow = machine.processVolumeChange(newVolume: 0.5625, now: now + 2.5)
        guard case .seek(let resetAction) = afterWindow else {
            return XCTFail("Expected seek after window expiration")
        }
        XCTAssertEqual(resetAction.deltaSeconds, 15)
        XCTAssertEqual(resetAction.streakCount, 1)
    }

    func testOppositeDirectionImmediatelyResetsToTierOne() {
        var machine = SwipeGestureStateMachine(
            config: GestureConfig(accelerationSteps: [15, 30, 60, 120], accelerationWindow: 1.8)
        )
        machine.activate(currentVolume: 0.5, now: 0.0)

        // 3 consecutive forward swipes: +15s, +30s, +60s
        _ = machine.processVolumeChange(newVolume: 0.5625, now: 1.0)
        _ = machine.processVolumeChange(newVolume: 0.5, now: 1.05)

        _ = machine.processVolumeChange(newVolume: 0.5625, now: 1.5)
        _ = machine.processVolumeChange(newVolume: 0.5, now: 1.55)

        let third = machine.processVolumeChange(newVolume: 0.5625, now: 2.0)
        guard case .seek(let thirdAction) = third else {
            return XCTFail("Expected third forward seek")
        }
        XCTAssertEqual(thirdAction.deltaSeconds, 60)
        _ = machine.processVolumeChange(newVolume: 0.5, now: 2.05)

        // Immediately swipe backward within acceleration window -> must reset to -15s (tier 1)
        let reverse = machine.processVolumeChange(newVolume: 0.4375, now: 2.4)
        guard case .seek(let reverseAction) = reverse else {
            return XCTFail("Expected reverse seek")
        }
        XCTAssertEqual(reverseAction.direction, .backward)
        XCTAssertEqual(reverseAction.deltaSeconds, -15)
        XCTAssertEqual(reverseAction.tierIndex, 0)
        XCTAssertEqual(reverseAction.streakCount, 1)
    }

    func testReboundTimeoutGracefullyAdoptsCurrentVolume() {
        var machine = SwipeGestureStateMachine(
            config: GestureConfig(reboundSuppressionWindow: 0.25, reboundTimeout: 0.65)
        )
        machine.activate(currentVolume: 0.5, now: 0.0)

        let first = machine.processVolumeChange(newVolume: 0.5625, now: 1.0)
        guard case .seek = first else { return XCTFail("Expected seek") }
        XCTAssertTrue(machine.isRebounding)

        // Suppose MPVolumeView failed to rebound; after timeout (1.0 + 0.70), new KVO arrives at 0.5625
        let timedOut = machine.processVolumeChange(newVolume: 0.5625, now: 1.75)
        XCTAssertEqual(timedOut, .ignored(.reboundTimedOut(adoptedVolume: 0.5625)))
        XCTAssertFalse(machine.isRebounding)
        XCTAssertEqual(machine.baselineVolume, 0.5625, accuracy: 0.0001)

        // Subsequent swipe from new baseline works normally
        let next = machine.processVolumeChange(newVolume: 0.625, now: 2.0)
        guard case .seek(let nextAction) = next else {
            return XCTFail("Expected seek after timeout recovery")
        }
        XCTAssertEqual(nextAction.direction, .forward)
    }

    func testFixed15SecondDefaultDoesNotAccelerate() {
        var machine = SwipeGestureStateMachine()
        machine.activate(currentVolume: 0.5, now: 0.0)

        var now: TimeInterval = 1.0
        for i in 1...4 {
            let event = machine.processVolumeChange(newVolume: 0.55, now: now)
            guard case .seek(let action) = event else {
                return XCTFail("Swipe \(i) expected seek")
            }
            XCTAssertEqual(action.deltaSeconds, 15)
            _ = machine.processVolumeChange(newVolume: 0.5, now: now + 0.08)
            now += 0.5
        }
    }

    func testDeactivatedStateIgnoresVolumeChanges() {
        var machine = SwipeGestureStateMachine()
        machine.activate(currentVolume: 0.5, now: 0.0)
        machine.deactivate()

        let event = machine.processVolumeChange(newVolume: 0.75, now: 1.0)
        XCTAssertEqual(event, .ignored(.inactive))
    }
}
