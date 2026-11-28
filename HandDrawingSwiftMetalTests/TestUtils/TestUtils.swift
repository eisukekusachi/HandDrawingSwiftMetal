//
//  Created by Eisuke Kusachi
//

import Core
import CoreGraphics

/// Shared helpers for unit tests.
enum TestUtils {

    /// Polls `condition` at `pollIntervalNanoseconds` until it returns `true` or `timeoutNanoseconds` elapses.
    ///
    /// - Returns: Whether `condition` was satisfied before the timeout.
    /// Use for async work with variable latency (debounce, Metal readback, CI runners).
    @discardableResult
    static func waitUntil(
        timeoutNanoseconds: UInt64 = 15_000_000_000,
        pollIntervalNanoseconds: UInt64 = 50_000_000,
        condition: @escaping () -> Bool
    ) async throws -> Bool {
        var remaining = timeoutNanoseconds
        while !condition(), remaining > 0 {
            try await Task.sleep(nanoseconds: pollIntervalNanoseconds)
            remaining = remaining > pollIntervalNanoseconds ? remaining - pollIntervalNanoseconds : 0
        }
        return condition()
    }

    /// Random canvas size within app-supported texture bounds.
    static func randomSize(
        width: ClosedRange<Int> = textureMinimumLength ... 4096,
        height: ClosedRange<Int> = textureMinimumLength ... 4096
    ) -> CGSize {
        CGSize(
            width: Int.random(in: width),
            height: Int.random(in: height)
        )
    }
}
