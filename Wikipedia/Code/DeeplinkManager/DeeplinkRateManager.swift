import CocoaLumberjackSwift

// MARK: - Rate Limiter

/// Simple rate limiter for deep link processing to prevent DoS attacks
///
/// Uses a sliding window algorithm to track request timestamps.
/// Thread-safe using a serial queue.
class DeepLinkRateLimiter {
    private let maxAttempts: Int
    private let timeWindow: TimeInterval
    private var timestamps: [Date] = []
    private let queue = DispatchQueue(label: "org.wikimedia.deeplink.ratelimiter")
    
    /// Creates a rate limiter
    ///
    /// - Parameters:
    ///   - maxAttempts: Maximum number of attempts allowed
    ///   - timeWindow: Time window in seconds
    init(maxAttempts: Int, timeWindow: TimeInterval) {
        self.maxAttempts = maxAttempts
        self.timeWindow = timeWindow
    }
    
    /// Checks if a request should be allowed
    ///
    /// - Returns: `true` if request is allowed, `false` if rate limit exceeded
    func allowRequest() -> Bool {
        return queue.sync {
            let now = Date()
            let cutoff = now.addingTimeInterval(-timeWindow)
            
            // Remove old timestamps outside the window
            timestamps.removeAll { $0 < cutoff }
            
            // Check if limit exceeded
            guard timestamps.count < maxAttempts else {
                DDLogWarn("DeepLinkRateLimiter: Rate limit exceeded - \(timestamps.count) attempts in last \(timeWindow)s")
                return false
            }
            
            // Record this attempt
            timestamps.append(now)
            return true
        }
    }
}
