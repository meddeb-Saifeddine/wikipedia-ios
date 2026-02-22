//~~~**DELETE THIS HEADER**~~~

import XCTest
import CoreLocation
@testable import Wikipedia

/// Unit tests for LocationsDeepLinkManager
///
/// Tests cover:
/// - URL parsing (valid and invalid URLs)
/// - Coordinate validation (range checks, NaN, Infinity)
/// - Name parameter sanitization (length, encoding, whitespace)
/// - NSUserActivity creation
/// - Security edge cases
final class LocationsDeepLinkManagerTests: XCTestCase {
    
    // MARK: - Valid URL Parsing Tests
    
    /// Test parsing a valid URL with all parameters
    func testParseValidURLWithAllParameters() {
        let url = URL(string: "wikipedia://locations?lat=52.5200&lon=13.4050&name=Berlin")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should successfully parse valid URL")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 52.5200, accuracy: 0.0001)
        XCTAssertEqual(result.coordinate.longitude, 13.4050, accuracy: 0.0001)
        XCTAssertEqual(result.name, "Berlin")
    }
    
    /// Test parsing a valid URL without name parameter
    func testParseValidURLWithoutName() {
        let url = URL(string: "wikipedia://locations?lat=48.8566&lon=2.3522")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should successfully parse URL without name")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 48.8566, accuracy: 0.0001)
        XCTAssertEqual(result.coordinate.longitude, 2.3522, accuracy: 0.0001)
        XCTAssertNil(result.name, "Name should be nil when not provided")
    }
    
    /// Test parsing with 'long' instead of 'lon'
    func testParseWithLongInsteadOfLon() {
        let url = URL(string: "wikipedia://locations?lat=51.5074&long=-0.1278")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should accept 'long' parameter for backwards compatibility")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 51.5074, accuracy: 0.0001)
        XCTAssertEqual(result.coordinate.longitude, -0.1278, accuracy: 0.0001)
    }
    
    /// Test that 'lon' takes precedence over 'long'
    func testLonTakesPrecedenceOverLong() {
        let url = URL(string: "wikipedia://locations?lat=40.7128&lon=-74.0060&long=10.0")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL")
            return
        }
        
        XCTAssertEqual(result.coordinate.longitude, -74.0060, accuracy: 0.0001, "'lon' should take precedence")
    }
    
    /// Test parsing with negative coordinates
    func testParseNegativeCoordinates() {
        let url = URL(string: "wikipedia://locations?lat=-33.8688&lon=-151.2093&name=Sydney")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse negative coordinates")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, -33.8688, accuracy: 0.0001)
        XCTAssertEqual(result.coordinate.longitude, -151.2093, accuracy: 0.0001)
    }
    
    /// Test parsing with zero coordinates
    func testParseZeroCoordinates() {
        let url = URL(string: "wikipedia://locations?lat=0.0&lon=0.0&name=Null%20Island")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Zero coordinates should be valid")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 0.0)
        XCTAssertEqual(result.coordinate.longitude, 0.0)
        XCTAssertEqual(result.name, "Null Island")
    }
    
    // MARK: - Invalid Scheme/Host Tests
    
    /// Test rejection of wrong scheme
    func testRejectWrongScheme() {
        let url = URL(string: "http://locations?lat=52.5&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject non-wikipedia scheme")
    }
    
    /// Test rejection of wrong host
    func testRejectWrongHost() {
        let url = URL(string: "wikipedia://articles?lat=52.5&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject non-locations host")
    }
    
    /// Test rejection of completely invalid URL
    func testRejectCompletelyInvalidURL() {
        let url = URL(string: "https://example.com")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject unrelated URLs")
    }
    
    // MARK: - Missing Parameter Tests
    
    /// Test rejection when latitude is missing
    func testRejectMissingLatitude() {
        let url = URL(string: "wikipedia://locations?lon=13.4&name=Berlin")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject URL missing latitude")
    }
    
    /// Test rejection when longitude is missing
    func testRejectMissingLongitude() {
        let url = URL(string: "wikipedia://locations?lat=52.5&name=Berlin")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject URL missing longitude")
    }
    
    /// Test rejection when both coordinates are missing
    func testRejectMissingBothCoordinates() {
        let url = URL(string: "wikipedia://locations?name=Berlin")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject URL missing both coordinates")
    }
    
    // MARK: - Invalid Coordinate Range Tests
    
    /// Test rejection of latitude > 90
    func testRejectLatitudeTooHigh() {
        let url = URL(string: "wikipedia://locations?lat=91.0&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject latitude > 90")
    }
    
    /// Test rejection of latitude < -90
    func testRejectLatitudeTooLow() {
        let url = URL(string: "wikipedia://locations?lat=-91.0&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject latitude < -90")
    }
    
    /// Test rejection of longitude > 180
    func testRejectLongitudeTooHigh() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=181.0")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject longitude > 180")
    }
    
    /// Test rejection of longitude < -180
    func testRejectLongitudeTooLow() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=-181.0")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject longitude < -180")
    }
    
    /// Test acceptance of latitude exactly at 90
    func testAcceptLatitudeExactly90() {
        let url = URL(string: "wikipedia://locations?lat=90.0&lon=0.0")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should accept latitude exactly 90 (North Pole)")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 90.0)
    }
    
    /// Test acceptance of latitude exactly at -90
    func testAcceptLatitudeExactlyMinus90() {
        let url = URL(string: "wikipedia://locations?lat=-90.0&lon=0.0")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should accept latitude exactly -90 (South Pole)")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, -90.0)
    }
    
    /// Test acceptance of longitude exactly at 180
    func testAcceptLongitudeExactly180() {
        let url = URL(string: "wikipedia://locations?lat=0.0&lon=180.0")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should accept longitude exactly 180")
            return
        }
        
        XCTAssertEqual(result.coordinate.longitude, 180.0)
    }
    
    /// Test acceptance of longitude exactly at -180
    func testAcceptLongitudeExactlyMinus180() {
        let url = URL(string: "wikipedia://locations?lat=0.0&lon=-180.0")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should accept longitude exactly -180")
            return
        }
        
        XCTAssertEqual(result.coordinate.longitude, -180.0)
    }
    
    // MARK: - Invalid Number Format Tests
    
    /// Test rejection of non-numeric latitude
    func testRejectNonNumericLatitude() {
        let url = URL(string: "wikipedia://locations?lat=abc&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject non-numeric latitude")
    }
    
    /// Test rejection of non-numeric longitude
    func testRejectNonNumericLongitude() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=xyz")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject non-numeric longitude")
    }
    
    /// Test rejection of empty latitude
    func testRejectEmptyLatitude() {
        let url = URL(string: "wikipedia://locations?lat=&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject empty latitude")
    }
    
    // MARK: - NaN and Infinity Tests (CRITICAL SECURITY)
    
    /// Test rejection of NaN latitude
    func testRejectNaNLatitude() {
        // Note: URL encoding of NaN might vary, but Double("NaN") should work
        let url = URL(string: "wikipedia://locations?lat=NaN&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject NaN latitude for security")
    }
    
    /// Test rejection of Infinity longitude
    func testRejectInfinityLongitude() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=Infinity")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result, "Should reject Infinity longitude for security")
    }
    
    // MARK: - Name Sanitization Tests
    
    /// Test URL-encoded name is decoded
    func testNameURLDecoding() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=San%20Francisco")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL with encoded name")
            return
        }
        
        XCTAssertEqual(result.name, "San Francisco", "Name should be URL-decoded")
    }
    
    /// Test name with special URL characters
    func testNameWithSpecialCharacters() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=Caf%C3%A9%20%26%20Bar")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL with special characters")
            return
        }
        
        XCTAssertEqual(result.name, "Café & Bar", "Should decode UTF-8 characters")
    }
    
    /// Test empty name is rejected
    func testEmptyNameIsRejected() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result?.name, "Empty name should be treated as nil")
    }
    
    /// Test whitespace-only name is rejected
    func testWhitespaceOnlyNameIsRejected() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=%20%20%20")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        XCTAssertNil(result?.name, "Whitespace-only name should be rejected")
    }
    
    /// Test name with leading/trailing whitespace is trimmed
    func testNameWithWhitespaceIsTrimmed() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=%20%20Berlin%20%20")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL")
            return
        }
        
        XCTAssertEqual(result.name, "Berlin", "Name should be trimmed")
    }
    
    /// Test very long name is truncated to 256 characters
    func testVeryLongNameIsTruncated() {
        let longName = String(repeating: "A", count: 300)
        let encodedName = longName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=\(encodedName)")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL")
            return
        }
        
        XCTAssertNotNil(result.name)
        XCTAssertLessThanOrEqual(result.name!.count, 256, "Name should be truncated to 256 chars")
    }
    
    /// Test name exactly at 256 character limit
    func testNameExactlyAt256CharacterLimit() {
        let exactName = String(repeating: "A", count: 256)
        let encodedName = exactName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=\(encodedName)")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse URL")
            return
        }
        
        XCTAssertEqual(result.name?.count, 256, "Should accept name exactly at limit")
    }
    
    /// Test name with newlines is handled
    func testNameWithNewlines() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=Line1%0ALine2")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        // After trimming whitespace and newlines, should be valid or sanitized
        XCTAssertNotNil(result?.name)
    }
    
    // MARK: - NSUserActivity Creation Tests
    
    /// Test creating activity from valid deep link
    func testMakeLocationsActivityWithValidDeepLink() {
        let deepLink = LocationsDeepLinkManager.LocationsDeepLink(
            coordinate: CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405),
            name: "Berlin"
        )
        
        let activity = LocationsDeepLinkManager.makeLocationsActivity(deepLink: deepLink)
        
        XCTAssertEqual(activity.title, "Places")
        XCTAssertNotNil(activity.userInfo)
        
        guard let userInfo = activity.userInfo else {
            XCTFail("userInfo should not be nil")
            return
        }
        
        XCTAssertEqual(userInfo["WMFPage"] as? String, "Places")
        
        guard let lat = userInfo[LocationsDeepLinkManager.userInfoKeyLat] as? Double,
              let lon = userInfo[LocationsDeepLinkManager.userInfoKeyLon] as? Double else {
            XCTFail("Coordinates should be present")
            return
        }
        
        XCTAssertEqual(lat, 52.52, accuracy: 0.0001)
        XCTAssertEqual(lon, 13.405, accuracy: 0.0001)
        XCTAssertEqual(userInfo[LocationsDeepLinkManager.userInfoKeyName] as? String, "Berlin")
    }
    
    /// Test creating activity without name
    func testMakeLocationsActivityWithoutName() {
        let deepLink = LocationsDeepLinkManager.LocationsDeepLink(
            coordinate: CLLocationCoordinate2D(latitude: 48.8566, longitude: 2.3522),
            name: nil
        )
        
        let activity = LocationsDeepLinkManager.makeLocationsActivity(deepLink: deepLink)
        
        guard let userInfo = activity.userInfo else {
            XCTFail("userInfo should not be nil")
            return
        }
        
        guard let lat = userInfo[LocationsDeepLinkManager.userInfoKeyLat] as? Double,
              let lon = userInfo[LocationsDeepLinkManager.userInfoKeyLon] as? Double else {
            XCTFail("Coordinates should be present")
            return
        }
        
        XCTAssertEqual(lat, 48.8566, accuracy: 0.0001)
        XCTAssertEqual(lon, 2.3522, accuracy: 0.0001)
        XCTAssertNil(userInfo[LocationsDeepLinkManager.userInfoKeyName], "Name key should not be present when nil")
    }
    
    /// Test activity type is consistent
    func testActivityTypeIsConsistent() {
        let deepLink = LocationsDeepLinkManager.LocationsDeepLink(
            coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            name: nil
        )
        
        let activity = LocationsDeepLinkManager.makeLocationsActivity(deepLink: deepLink)
        
        XCTAssertEqual(activity.activityType, "org.wikimedia.wikipedia.places")
    }
    
    // MARK: - Round-Trip Tests
    
    /// Test parsing and creating activity in sequence
    func testRoundTripParseAndCreateActivity() {
        let originalURL = URL(string: "wikipedia://locations?lat=40.7128&lon=-74.0060&name=New%20York")!
        
        guard let deepLink = LocationsDeepLinkManager.parse(url: originalURL) else {
            XCTFail("Failed to parse URL")
            return
        }
        
        let activity = LocationsDeepLinkManager.makeLocationsActivity(deepLink: deepLink)
        
        guard let userInfo = activity.userInfo else {
            XCTFail("userInfo should not be nil")
            return
        }
        
        guard let lat = userInfo[LocationsDeepLinkManager.userInfoKeyLat] as? Double,
              let lon = userInfo[LocationsDeepLinkManager.userInfoKeyLon] as? Double else {
            XCTFail("Coordinates should be present")
            return
        }
        
        XCTAssertEqual(lat, 40.7128, accuracy: 0.0001)
        XCTAssertEqual(lon, -74.0060, accuracy: 0.0001)
        XCTAssertEqual(userInfo[LocationsDeepLinkManager.userInfoKeyName] as? String, "New York")
    }
    
    // MARK: - Real-World Location Tests
    
    /// Test famous world locations
    func testFamousWorldLocations() {
        let locations = [
            ("Eiffel Tower", 48.8584, 2.2945),
            ("Statue of Liberty", 40.6892, -74.0445),
            ("Sydney Opera House", -33.8568, 151.2153),
            ("Great Wall of China", 40.4319, 116.5704),
            ("Machu Picchu", -13.1631, -72.5450)
        ]
        
        for (name, lat, lon) in locations {
            let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
            let url = URL(string: "wikipedia://locations?lat=\(lat)&lon=\(lon)&name=\(encodedName)")!
            
            guard let result = LocationsDeepLinkManager.parse(url: url) else {
                XCTFail("Should parse \(name)")
                continue
            }
            
            XCTAssertEqual(result.coordinate.latitude, lat, accuracy: 0.0001)
            XCTAssertEqual(result.coordinate.longitude, lon, accuracy: 0.0001)
            XCTAssertEqual(result.name, name)
        }
    }
    
    // MARK: - Edge Case Tests
    
    /// Test with query parameters in different order
    func testParametersInDifferentOrder() {
        let url1 = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=Berlin")!
        let url2 = URL(string: "wikipedia://locations?name=Berlin&lat=52.5&lon=13.4")!
        let url3 = URL(string: "wikipedia://locations?lon=13.4&name=Berlin&lat=52.5")!
        
        guard let result1 = LocationsDeepLinkManager.parse(url: url1),
              let result2 = LocationsDeepLinkManager.parse(url: url2),
              let result3 = LocationsDeepLinkManager.parse(url: url3) else {
            XCTFail("Should parse URLs in any order")
            return
        }
        
        XCTAssertEqual(result1.coordinate.latitude, result2.coordinate.latitude, accuracy: 0.0001)
        XCTAssertEqual(result2.coordinate.latitude, result3.coordinate.latitude, accuracy: 0.0001)
    }
    
    /// Test with extra query parameters (should be ignored)
    func testIgnoresExtraQueryParameters() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=Berlin&extra=ignored&foo=bar")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should ignore extra parameters")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 52.5, accuracy: 0.0001)
        XCTAssertEqual(result.name, "Berlin")
    }
    
    /// Test with duplicate parameters (last one wins)
    func testDuplicateParameters() {
        let url = URL(string: "wikipedia://locations?lat=52.5&lat=48.8&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        // URLComponents behavior: usually returns first occurrence
        XCTAssertNotNil(result, "Should handle duplicate parameters")
    }
    
    /// Test with high precision coordinates
    func testHighPrecisionCoordinates() {
        let url = URL(string: "wikipedia://locations?lat=52.5200066&lon=13.4049540")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should parse high precision coordinates")
            return
        }
        
        XCTAssertEqual(result.coordinate.latitude, 52.5200066, accuracy: 0.0000001)
        XCTAssertEqual(result.coordinate.longitude, 13.4049540, accuracy: 0.0000001)
    }
    
    // MARK: - Security Attack Tests
    
    /// Test SQL injection attempt in name
    func testSQLInjectionAttemptInName() {
        let maliciousName = "Berlin'; DROP TABLE locations; --"
        let encodedName = maliciousName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=\(encodedName)")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        // Should parse but sanitize the name
        XCTAssertNotNil(result)
        // Name should be truncated/sanitized but not cause issues
        XCTAssertNotNil(result?.name)
    }
    
    /// Test XSS attempt in name
    func testXSSAttemptInName() {
        let maliciousName = "<script>alert('XSS')</script>"
        let encodedName = maliciousName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "wikipedia://locations?lat=52.5&lon=13.4&name=\(encodedName)")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        // Should parse (name is just a string, rendering layer should escape)
        XCTAssertNotNil(result)
        XCTAssertNotNil(result?.name)
    }
    
    /// Test extremely long coordinate string (potential buffer overflow)
    func testExtremelyLongCoordinateString() {
        let longNumber = String(repeating: "9", count: 1000)
        let url = URL(string: "wikipedia://locations?lat=\(longNumber)&lon=13.4")!
        
        let result = LocationsDeepLinkManager.parse(url: url)
        
        // Should reject due to range validation
        XCTAssertNil(result, "Should reject extremely large coordinate values")
    }
    
    /// Test unicode characters in name
    func testUnicodeCharactersInName() {
        let unicodeName = "東京🗼🇯🇵"
        let encodedName = unicodeName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
        let url = URL(string: "wikipedia://locations?lat=35.6762&lon=139.6503&name=\(encodedName)")!
        
        guard let result = LocationsDeepLinkManager.parse(url: url) else {
            XCTFail("Should handle Unicode")
            return
        }
        
        XCTAssertEqual(result.name, unicodeName, "Should handle Unicode correctly")
    }
    
    // MARK: - Performance Tests
    
    /// Test parsing performance with many URLs
    func testParsingPerformance() {
        let urls = (0..<1000).map { i in
            URL(string: "wikipedia://locations?lat=\(Double(i % 90))&lon=\(Double(i % 180))")!
        }
        
        measure {
            for url in urls {
                _ = LocationsDeepLinkManager.parse(url: url)
            }
        }
    }
}
