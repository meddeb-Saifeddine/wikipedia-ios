
import XCTest
@testable import Wikipedia

/// Unit tests for DeepLinkRateLimiter
///
/// Tests cover:
/// - Normal operation (allowing requests within limits)
/// - Rate limiting (blocking requests when limit exceeded)
/// - Sliding window behavior (old requests expire)
/// - Thread safety (concurrent access)
/// - Edge cases (zero attempts, boundary conditions)
final class DeepLinkRateLimiterTests: XCTestCase {
    
    // MARK: - Basic Functionality Tests
    
    /// Test that requests are allowed when under the limit
    func testAllowsRequestsUnderLimit() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 5, timeWindow: 10.0)
        
        // First 5 requests should be allowed
        XCTAssertTrue(limiter.allowRequest(), "First request should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Second request should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Third request should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Fourth request should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Fifth request should be allowed")
    }
    
    /// Test that the 6th request is blocked when limit is 5
    func testBlocksRequestWhenLimitExceeded() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 5, timeWindow: 10.0)
        
        // Use up all 5 allowed requests
        for _ in 0..<5 {
            _ = limiter.allowRequest()
        }
        
        // 6th request should be blocked
        XCTAssertFalse(limiter.allowRequest(), "Sixth request should be blocked when limit is 5")
    }
    
    /// Test that multiple requests are blocked after limit is reached
    func testBlocksMultipleRequestsAfterLimit() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 3, timeWindow: 10.0)
        
        // Use up all 3 allowed requests
        for _ in 0..<3 {
            _ = limiter.allowRequest()
        }
        
        // Next 10 requests should all be blocked
        for i in 0..<10 {
            XCTAssertFalse(
                limiter.allowRequest(),
                "Request \(i + 4) should be blocked after limit of 3 is reached"
            )
        }
    }
    
    // MARK: - Sliding Window Tests
    
    /// Test that old requests expire and new requests are allowed
    func testSlidingWindowAllowsNewRequestsAfterTimeWindow() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 2, timeWindow: 1.0) // 1 second window
        
        // Use up the limit
        XCTAssertTrue(limiter.allowRequest(), "First request should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Second request should be allowed")
        XCTAssertFalse(limiter.allowRequest(), "Third request should be blocked")
        
        // Wait for time window to pass
        let expectation = XCTestExpectation(description: "Wait for time window")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2.0)
        
        // Should allow new requests now
        XCTAssertTrue(limiter.allowRequest(), "Request after time window should be allowed")
        XCTAssertTrue(limiter.allowRequest(), "Second request after time window should be allowed")
    }
    
    /// Test that partial window expiration allows partial requests
    func testPartialWindowExpirationAllowsPartialRequests() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 3, timeWindow: 1.0)
        
        // First request
        XCTAssertTrue(limiter.allowRequest())
        
        // Wait 0.6 seconds
        let expectation1 = XCTestExpectation(description: "Wait 0.6s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            expectation1.fulfill()
        }
        wait(for: [expectation1], timeout: 1.0)
        
        // Second and third requests
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertTrue(limiter.allowRequest())
        
        // Fourth should be blocked (3 requests in last 0.6s)
        XCTAssertFalse(limiter.allowRequest())
        
        // Wait another 0.5 seconds (total 1.1s from first request)
        let expectation2 = XCTestExpectation(description: "Wait another 0.5s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            expectation2.fulfill()
        }
        wait(for: [expectation2], timeout: 1.0)
        
        // First request should have expired, so new request allowed
        XCTAssertTrue(limiter.allowRequest(), "Request after first timestamp expires should be allowed")
    }
    
    // MARK: - Thread Safety Tests
    
    /// Test concurrent access from multiple threads
    func testThreadSafetyConcurrentRequests() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 10, timeWindow: 5.0)
        let expectation = XCTestExpectation(description: "Concurrent requests complete")
        let iterations = 20
        var allowedCount = 0
        var deniedCount = 0
        let lock = NSLock()
        
        // Launch 20 concurrent requests (should allow exactly 10, deny 10)
        DispatchQueue.concurrentPerform(iterations: iterations) { _ in
            let allowed = limiter.allowRequest()
            lock.lock()
            if allowed {
                allowedCount += 1
            } else {
                deniedCount += 1
            }
            lock.unlock()
        }
        
        expectation.fulfill()
        wait(for: [expectation], timeout: 2.0)
        
        // Should have exactly 10 allowed and 10 denied
        XCTAssertEqual(allowedCount, 10, "Should allow exactly 10 requests")
        XCTAssertEqual(deniedCount, 10, "Should deny exactly 10 requests")
    }
    
    /// Test that concurrent requests don't cause race conditions
    func testThreadSafetyNoRaceConditions() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 5, timeWindow: 10.0)
        let expectation = XCTestExpectation(description: "No race conditions")
        let iterations = 100
        var results: [Bool] = []
        let lock = NSLock()
        
        // Fire 100 concurrent requests rapidly
        DispatchQueue.concurrentPerform(iterations: iterations) { _ in
            let result = limiter.allowRequest()
            lock.lock()
            results.append(result)
            lock.unlock()
        }
        
        expectation.fulfill()
        wait(for: [expectation], timeout: 3.0)
        
        let allowedCount = results.filter { $0 }.count
        
        // Should allow no more than 5 requests
        XCTAssertLessThanOrEqual(allowedCount, 5, "Should never allow more than max attempts")
        XCTAssertEqual(results.count, iterations, "Should process all requests")
    }
    
    // MARK: - Edge Case Tests
    
    /// Test with maxAttempts = 0 (all requests blocked)
    func testZeroMaxAttempts() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 0, timeWindow: 10.0)
        
        XCTAssertFalse(limiter.allowRequest(), "Should block all requests when maxAttempts is 0")
        XCTAssertFalse(limiter.allowRequest(), "Should block all requests when maxAttempts is 0")
    }
    
    /// Test with maxAttempts = 1 (only one request allowed)
    func testSingleMaxAttempt() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 1, timeWindow: 10.0)
        
        XCTAssertTrue(limiter.allowRequest(), "First request should be allowed")
        XCTAssertFalse(limiter.allowRequest(), "Second request should be blocked when max is 1")
    }
    
    /// Test with very short time window
    func testVeryShortTimeWindow() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 2, timeWindow: 0.1) // 100ms
        
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertFalse(limiter.allowRequest())
        
        // Wait 150ms
        let expectation = XCTestExpectation(description: "Wait for short window")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 0.5)
        
        // Should allow new requests
        XCTAssertTrue(limiter.allowRequest(), "Should allow request after short window expires")
    }
    
    /// Test with very long time window
    func testVeryLongTimeWindow() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 3, timeWindow: 3600.0) // 1 hour
        
        // Use up limit
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertTrue(limiter.allowRequest())
        XCTAssertFalse(limiter.allowRequest())
        
        // Wait 1 second (still within 1 hour window)
        let expectation = XCTestExpectation(description: "Wait 1 second")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2.0)
        
        // Should still be blocked
        XCTAssertFalse(limiter.allowRequest(), "Should still be blocked within long time window")
    }
    
    /// Test with large maxAttempts
    func testLargeMaxAttempts() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 1000, timeWindow: 10.0)
        
        // Should allow many requests
        for i in 0..<1000 {
            XCTAssertTrue(limiter.allowRequest(), "Request \(i + 1) should be allowed within large limit")
        }
        
        // 1001st should be blocked
        XCTAssertFalse(limiter.allowRequest(), "Request 1001 should be blocked")
    }
    
    // MARK: - Realistic Scenario Tests
    
    /// Test typical Wikipedia deep link usage pattern
    func testRealisticUsagePattern() {
        // Real-world configuration from SceneDelegate
        let limiter = DeepLinkRateLimiter(maxAttempts: 5, timeWindow: 10.0)
        
        // Normal user clicks 3 links in quick succession
        XCTAssertTrue(limiter.allowRequest(), "User's first link should work")
        XCTAssertTrue(limiter.allowRequest(), "User's second link should work")
        XCTAssertTrue(limiter.allowRequest(), "User's third link should work")
        
        // Wait 2 seconds (user reading)
        let expectation = XCTestExpectation(description: "User reading")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3.0)
        
        // User clicks 2 more links
        XCTAssertTrue(limiter.allowRequest(), "User's fourth link should work")
        XCTAssertTrue(limiter.allowRequest(), "User's fifth link should work")
        
        // User accidentally double-clicks (or malicious app tries to spam)
        XCTAssertFalse(limiter.allowRequest(), "Sixth rapid click should be blocked")
    }
    
    /// Test malicious attack scenario
    func testMaliciousAttackScenario() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 5, timeWindow: 10.0)
        
        // Attacker tries to spam 100 deep links
        var blockedCount = 0
        for _ in 0..<100 {
            if !limiter.allowRequest() {
                blockedCount += 1
            }
        }
        
        // Should block 95 out of 100 requests
        XCTAssertEqual(blockedCount, 95, "Should block 95 attack requests out of 100")
    }
    
    // MARK: - Boundary Condition Tests
    
    /// Test exactly at the limit boundary
    func testExactlyAtLimitBoundary() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 3, timeWindow: 10.0)
        
        XCTAssertTrue(limiter.allowRequest()) // 1/3
        XCTAssertTrue(limiter.allowRequest()) // 2/3
        XCTAssertTrue(limiter.allowRequest()) // 3/3 (exactly at limit)
        
        // Next should be blocked (over limit)
        XCTAssertFalse(limiter.allowRequest(), "Request at 4/3 should be blocked")
    }
    
    /// Test timestamp exactly at cutoff boundary
    func testTimestampExactlyAtCutoffBoundary() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 2, timeWindow: 1.0)
        
        // First request
        XCTAssertTrue(limiter.allowRequest())
        
        // Wait exactly 1.0 seconds (exactly at cutoff)
        let expectation = XCTestExpectation(description: "Wait exactly 1.0s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1.5)
        
        // First request should have expired (or be right at boundary)
        // Either way, should allow at least 2 more requests
        XCTAssertTrue(limiter.allowRequest(), "Should allow request after 1.0s")
        XCTAssertTrue(limiter.allowRequest(), "Should allow second request after 1.0s")
    }
    
    // MARK: - Multiple Instance Tests
    
    /// Test that multiple limiter instances are independent
    func testMultipleLimiterInstancesAreIndependent() {
        let limiter1 = DeepLinkRateLimiter(maxAttempts: 2, timeWindow: 10.0)
        let limiter2 = DeepLinkRateLimiter(maxAttempts: 2, timeWindow: 10.0)
        
        // Use up limiter1
        XCTAssertTrue(limiter1.allowRequest())
        XCTAssertTrue(limiter1.allowRequest())
        XCTAssertFalse(limiter1.allowRequest())
        
        // limiter2 should still allow requests
        XCTAssertTrue(limiter2.allowRequest(), "Second limiter should be independent")
        XCTAssertTrue(limiter2.allowRequest(), "Second limiter should be independent")
    }
    
    // MARK: - Performance Tests
    
    /// Test performance of allowRequest under normal load
    func testPerformanceUnderNormalLoad() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 10, timeWindow: 10.0)
        
        measure {
            // Measure time to process 100 requests
            for _ in 0..<100 {
                _ = limiter.allowRequest()
            }
        }
    }
    
    /// Test performance with large timestamp array
    func testPerformanceWithLargeTimestampArray() {
        let limiter = DeepLinkRateLimiter(maxAttempts: 1000, timeWindow: 60.0)
        
        // Fill up with 1000 timestamps
        for _ in 0..<1000 {
            _ = limiter.allowRequest()
        }
        
        measure {
            // Measure cleanup performance
            _ = limiter.allowRequest()
        }
    }
}
