// Compile with AppModel.swift for a booted visionOS simulator, then run with
// xcrun simctl spawn booted <compiled executable>. From the repository root:
// echo 'enum StartupSequencePhase: Int { case panelFadeIn, warning, warningExiting, loading, loadingExiting, movingTitle }' > /tmp/startup-phase-stub.swift
// xcrun swiftc -sdk "$(xcrun --sdk xrsimulator --show-sdk-path)" -target arm64-apple-xros2.0-simulator -swift-version 5 -default-isolation MainActor -parse-as-library 'Space Dots/AppModel.swift' /tmp/startup-phase-stub.swift Tests/MovieDimmingChecks.swift -o /tmp/movie-dimming-checks
// xcrun simctl spawn booted /tmp/movie-dimming-checks
import Foundation
import SwiftUI

@main
struct MovieDimmingChecks {
    @MainActor static func main() {
        let model = AppModel()
        precondition(!model.youtubePlaybackHasStarted,
                     "Startup must not be playing")

        model.experienceScreen = .theMoment
        precondition(!model.youtubePlaybackHasStarted,
                     "Explanation must not be playing")

        // A playing status while the start screen is visible must not dim.
        model.youtubePlayerDidUpdate(time: 0.0, duration: 69.0, state: 1)
        precondition(!model.youtubePlaybackHasStarted,
                     "Pre-start playback status must be ignored")

        // Real playback activates Apple's native preference immediately.
        // Use the real start path so the playback request is recorded too.
        model.startTheMomentPlayback()
        precondition(model.theMomentPlaybackWasRequested,
                     "Start path must record the playback request")
        precondition(!model.shouldShowStartScreen,
                     "Start path must hide the start screen")
        model.youtubePlayerDidUpdate(time: 0.0, duration: 69.0, state: 1)
        precondition(model.youtubePlaybackHasStarted,
                     "Real playback must be detected")

        model.resetTheMomentPlayback()
        precondition(!model.youtubePlaybackHasStarted,
                     "Reset must stop playback")

        print("PASS: native movie dimming is direct and playback-driven")
    }
}
