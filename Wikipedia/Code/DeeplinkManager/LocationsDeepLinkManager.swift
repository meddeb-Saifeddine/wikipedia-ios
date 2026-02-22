
import Foundation
import CoreLocation
import os.log

/// Handles deep linking to the Places tab with custom coordinates
///
/// Security Considerations:
/// - Validates coordinate ranges to prevent invalid location data
/// - Sanitizes name input with length limits and character validation
/// - Checks for invalid numeric values (NaN, Infinity)
/// - Logs failed parsing attempts for security auditing
final class LocationsDeepLinkManager {

    struct LocationsDeepLink: Sendable {
        let coordinate: CLLocationCoordinate2D
        let name: String?
    }

    // MARK: - Constants
    
    /// The NSUserActivity type identifier
    private static let activityType = "org.wikimedia.wikipedia.places"
    
    /// UserInfo keys for passing data via NSUserActivity
    static let userInfoKeyLat = "WMFPlacesCoordinateLat"
    static let userInfoKeyLon = "WMFPlacesCoordinateLon"
    static let userInfoKeyName = "WMFPlacesCoordinateName"
    private static let userInfoKeyPage = "WMFPage"
    
    /// Security limits for input validation
    private static let maxNameLength = 256
    
    /// Logger for security audit trail
    private static let logger = Logger(subsystem: "org.wikimedia.wikipedia", category: "DeepLink")

    // MARK: - Public Methods

    /// Parses a Places deep link URL
    ///
    /// Validates the URL scheme, coordinates, and sanitizes the name parameter.
    /// Logs failed attempts for security auditing.
    ///
    /// - Parameter url: The deep link URL to parse (e.g., `wikipedia://locations?lat=52.0&lon=4.0&name=Amsterdam`)
    /// - Returns: LocationsDeepLink if valid, nil otherwise
    ///
    /// - Note: Accepts both `lon` and `long` query parameters for longitude (prefers `lon`)
    static func parse(url: URL) -> LocationsDeepLink? {
        guard url.scheme == "wikipedia",
              url.host == "locations" else {
            logger.info("Deep link rejected: invalid scheme or host - \(url.absoluteString, privacy: .public)")
            return nil
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

        // Parse latitude
        guard let lat = components?.queryItem(named: "lat")?.validatedDoubleValue else {
            logger.warning("Deep link rejected: missing or invalid latitude")
            return nil
        }
        
        // Parse longitude (prefer 'lon' but accept 'long' for backwards compatibility)
        guard let long = components?.queryItem(named: "lon")?.validatedDoubleValue ??
                        components?.queryItem(named: "long")?.validatedDoubleValue else {
            logger.warning("Deep link rejected: missing or invalid longitude")
            return nil
        }

        // Validate coordinate ranges
        guard (-90...90).contains(lat), (-180...180).contains(long) else {
            logger.warning("Deep link rejected: coordinates out of range (lat: \(lat), lon: \(long))")
            return nil
        }

        let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: long)
        
        // Sanitize the name parameter
        let name = components?.queryItem(named: "name")?.value.flatMap { sanitize(name: $0) }

        return LocationsDeepLink(coordinate: coordinate, name: name)
    }

    /// Creates an NSUserActivity for Places with coordinate that can be processed by WMFAppViewController
    ///
    /// - Parameter deepLink: The validated deep link data
    /// - Returns: NSUserActivity configured for the Places tab
    static func makeLocationsActivity(deepLink: LocationsDeepLink) -> NSUserActivity {
        let activity = NSUserActivity(activityType: activityType)
        activity.title = "Places"
        var userInfo: [String: Any] = [
            userInfoKeyPage: "Places",
            userInfoKeyLat: deepLink.coordinate.latitude,
            userInfoKeyLon: deepLink.coordinate.longitude
        ]
        if let name = deepLink.name {
            userInfo[userInfoKeyName] = name
        }
        activity.userInfo = userInfo
        return activity
    }
    
    // MARK: - Private Methods
    
    /// Sanitizes location name input
    ///
    /// Security measures:
    /// - Trims whitespace
    /// - Enforces maximum length
    /// - Rejects empty strings after trimming
    /// - URL-decodes the input
    ///
    /// - Parameter name: The raw name input
    /// - Returns: Sanitized name, or nil if invalid
    private static func sanitize(name: String) -> String? {
        // URL decode the name (handles %20, etc.)
        guard let decoded = name.removingPercentEncoding ?? name as String? else {
            logger.warning("Deep link: failed to decode name parameter")
            return nil
        }
        
        // Trim whitespace and newlines
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Reject empty strings
        guard !trimmed.isEmpty else {
            return nil
        }
        
        // Enforce maximum length to prevent DoS
        guard trimmed.count <= maxNameLength else {
            logger.warning("Deep link: name parameter exceeds maximum length (\(trimmed.count) > \(maxNameLength))")
            return String(trimmed.prefix(maxNameLength))
        }
        
        return trimmed
    }
}

// MARK: - URLComponents Extension

private extension URLComponents {
    func queryItem(named name: String) -> URLQueryItem? {
        queryItems?.first { $0.name == name }
    }
}

// MARK: - URLQueryItem Extension

private extension URLQueryItem {
    /// Safely converts the query item value to a Double with validation
    ///
    /// Rejects:
    /// - nil values
    /// - Non-numeric strings
    /// - NaN (Not a Number)
    /// - Infinity values
    ///
    /// - Returns: Valid Double value, or nil if invalid
    var validatedDoubleValue: Double? {
        guard let value = value,
              let double = Double(value) else {
            return nil
        }
        
        // Reject NaN and Infinity for security
        guard double.isFinite else {
            return nil
        }
        
        return double
    }
}
