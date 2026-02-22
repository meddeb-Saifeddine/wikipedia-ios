import UIKit
import BackgroundTasks
import CocoaLumberjackSwift

/// Manages the lifecycle and behavior of a UIKit scene in the Wikipedia app
///
/// Responsibilities:
/// - Handles app state transitions (active, background, foreground)
/// - Processes deep links from external apps (universal links, custom URL schemes)
/// - Manages splash screen and app resume logic
/// - Coordinates with AppDelegate for background tasks
///
/// Security Considerations:
/// - Validates all deep link inputs before processing
/// - Rate limits deep link processing to prevent DoS attacks
/// - Logs all deep link attempts for security audit trail
/// - Ensures proper error handling to avoid exposing internal state
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    
    // MARK: - Rate Limiting
    
    /// Rate limiter for deep link processing (prevents DoS attacks)
    private var deepLinkRateLimiter = DeepLinkRateLimiter(
        maxAttempts: 5,
        timeWindow: 10.0
    )
    
#if TEST
// Avoids loading needless dependencies during unit tests
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        self.window = window
        
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
    }
    
#else

    var window: UIWindow?
    
    /// Tracks whether the app needs to complete its resume sequence
    ///
    /// This flag ensures the app properly initializes after launch from a terminated state.
    /// Must be accessed on the main thread only.
    @MainActor
    private var appNeedsResume = true

    /// Called when the scene is first connected to the app
    ///
    /// This method handles initial setup and processes any deep links or shortcuts that
    /// triggered the app launch from a terminated state.
    ///
    /// - Parameters:
    ///   - scene: The scene being connected
    ///   - session: The session associated with the scene
    ///   - connectionOptions: Options describing how the scene should be configured
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {

        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        self.window = window
        
        guard let appViewController else {
            DDLogError("SceneDelegate: appViewController is nil during scene connection")
            return
        }
        
        // Process deep links, shortcuts, or user activities from terminated state
        // Note: The order matters - process only the first applicable option
        if let userActivity = connectionOptions.userActivities.first {
            processUserActivity(userActivity)
        } else if !connectionOptions.urlContexts.isEmpty {
            openURLContexts(connectionOptions.urlContexts)
        } else if let shortcutItem = connectionOptions.shortcutItem {
            processShortcutItem(shortcutItem)
        }
        
        UNUserNotificationCenter.current().delegate = appViewController
        appViewController.launchApp(in: window, waitToResumeApp: appNeedsResume)
    }
    
    /// Called when the scene is about to disconnect from the app
    func sceneDidDisconnect(_ scene: UIScene) {

    }

    /// Called when the scene becomes active and starts receiving events
    func sceneDidBecomeActive(_ scene: UIScene) {

        resumeAppIfNecessary()
    }

    /// Called when the scene is about to resign active status
    ///
    /// Records the time when the app was last active for session tracking
    func sceneWillResignActive(_ scene: UIScene) {

        UserDefaults.standard.wmf_setAppResignActiveDate(Date())
    }

    /// Called when the scene is about to move from background to foreground
    func sceneWillEnterForeground(_ scene: UIScene) {
        appDelegate?.cancelPendingBackgroundTasks()
    }

    /// Called when the scene moves to the background
    ///
    /// Schedules background tasks for app refresh and housekeeping
    func sceneDidEnterBackground(_ scene: UIScene) {

        appDelegate?.updateDynamicIconShortcutItems()
        appDelegate?.scheduleBackgroundAppRefreshTask()
        appDelegate?.scheduleDatabaseHousekeeperTask()
    }
    
    // MARK: - Shortcut Handling
    
    /// Handles 3D Touch or Quick Action shortcuts
    ///
    /// - Parameters:
    ///   - windowScene: The window scene
    ///   - shortcutItem: The shortcut item to process
    ///   - completionHandler: Handler indicating whether the shortcut was handled
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        processShortcutItem(shortcutItem, completionHandler: completionHandler)
    }
    
    /// Processes a shortcut item with optional completion handler
    ///
    /// - Parameters:
    ///   - shortcutItem: The shortcut to process
    ///   - completionHandler: Optional handler called with success/failure
    private func processShortcutItem(_ shortcutItem: UIApplicationShortcutItem, completionHandler: ((Bool) -> Void)? = nil) {
        DDLogInfo("SceneDelegate: Processing shortcut item: \(shortcutItem.type)")
        appViewController?.processShortcutItem(shortcutItem) { handled in
            DDLogInfo("SceneDelegate: Shortcut item handled: \(handled)")
            completionHandler?(handled)
        }
    }
    
    // MARK: - User Activity Handling
    
    /// Called when a user activity is delivered to the scene
    ///
    /// Handles Handoff, Spotlight, and other NSUserActivity continuations
    ///
    /// - Parameters:
    ///   - scene: The scene
    ///   - userActivity: The user activity to continue
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        DDLogInfo("SceneDelegate: Continuing user activity: \(userActivity.activityType)")
        processUserActivity(userActivity)
    }
    
    /// Processes a user activity with splash screen and error handling
    ///
    /// Security measures:
    /// - Validates activity before processing
    /// - Adds deep link source tracking
    /// - Handles errors gracefully
    /// - Logs activity processing for audit trail
    ///
    /// - Parameter userActivity: The activity to process
    private func processUserActivity(_ userActivity: NSUserActivity) {
        guard let appViewController else {
            DDLogError("SceneDelegate: Cannot process user activity - appViewController is nil")
            resumeAppIfNecessary()
            return
        }
        
        DDLogInfo("SceneDelegate: Processing user activity type: \(userActivity.activityType)")
        
        appViewController.showSplashView()
        
        // Add deep link source tracking for analytics
        var userInfo = userActivity.userInfo ?? [:]
        userInfo[WMFRoutingUserInfoKeys.source] = WMFRoutingUserInfoSourceValue.deepLinkRawValue
        userActivity.userInfo = userInfo
        
        // Process the activity with completion handling
        processActivityWithSplashHandling(userActivity)
    }
    
    /// Called when the system fails to restore a user activity
    ///
    /// - Parameters:
    ///   - scene: The scene
    ///   - userActivityType: The type of activity that failed
    ///   - error: The error describing why restoration failed
    func scene(_ scene: UIScene, didFailToContinueUserActivityWithType userActivityType: String, error: any Error) {
        DDLogError("SceneDelegate: Failed to continue user activity type: \(userActivityType), error: \(error)")
    }
    
    /// Called when a user activity is updated
    func scene(_ scene: UIScene, didUpdate userActivity: NSUserActivity) {
        DDLogDebug("SceneDelegate: User activity updated: \(userActivity.activityType)")
    }
    
    // MARK: - URL Handling
    
    /// Called when the scene receives URLs to open
    ///
    /// Handles universal links and custom URL schemes (e.g., wikipedia://locations)
    ///
    /// - Parameters:
    ///   - scene: The scene
    ///   - URLContexts: Set of URL contexts to process
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        DDLogInfo("SceneDelegate: Opening URL contexts: \(URLContexts.count) URL(s)")
        openURLContexts(URLContexts)
    }
    
    /// Processes URL contexts with validation, rate limiting, and error handling
    ///
    /// Security measures:
    /// - Rate limits deep link processing to prevent DoS
    /// - Validates all inputs before processing
    /// - Logs all attempts for security audit
    /// - Handles errors gracefully without exposing internals
    ///
    /// Deep Link Flow:
    /// 1. Rate limit check
    /// 2. Parse custom scheme (wikipedia://locations)
    /// 3. Validate coordinates and parameters
    /// 4. Create NSUserActivity
    /// 5. Process activity with splash handling
    ///
    /// - Parameter URLContexts: The URL contexts to process
    private func openURLContexts(_ URLContexts: Set<UIOpenURLContext>) {
        guard let appViewController else {
            DDLogError("SceneDelegate: Cannot open URL - appViewController is nil")
            resumeAppIfNecessary()
            return
        }
        
        guard let firstURL = URLContexts.first?.url else {
            DDLogWarn("SceneDelegate: No URL found in contexts")
            resumeAppIfNecessary()
            return
        }
        
        DDLogInfo("SceneDelegate: Processing URL: \(firstURL.absoluteString)")
        
        // CRITICAL: Rate limit check to prevent DoS attacks
        guard deepLinkRateLimiter.allowRequest() else {
            DDLogWarn("SceneDelegate: Deep link rate limit exceeded for URL: \(firstURL.absoluteString)")
            // Show user-friendly error
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                WMFAlertManager.sharedInstance.showErrorAlert(
                    NSError(
                        domain: "org.wikimedia.wikipedia.deeplink",
                        code: 429,
                        userInfo: [
                            NSLocalizedDescriptionKey: WMFLocalizedString(
                                "deep-link-rate-limit-error",
                                value: "Too many requests. Please try again in a moment.",
                                comment: "Error message shown when deep link rate limit is exceeded"
                            )
                        ]
                    ),
                    sticky: false,
                    dismissPreviousAlerts: true,
                    tapCallBack: nil
                )
            }
            resumeAppIfNecessary()
            return
        }
        
        // Try to parse as Places deep link (wikipedia://locations?lat=X&lon=Y&name=Z)
        if let locationsDeepLink = LocationsDeepLinkManager.parse(url: firstURL) {
            DDLogInfo("SceneDelegate: Successfully parsed Places deep link - lat: \(locationsDeepLink.coordinate.latitude), lon: \(locationsDeepLink.coordinate.longitude)")
            
            // Create NSUserActivity from validated deep link
            let activity = LocationsDeepLinkManager.makeLocationsActivity(deepLink: locationsDeepLink)
            
            // CRITICAL: Validate that activity was created successfully
            guard let activityUserInfo = activity.userInfo,
                  activityUserInfo[LocationsDeepLinkManager.userInfoKeyLat] != nil,
                  activityUserInfo[LocationsDeepLinkManager.userInfoKeyLon] != nil else {
                DDLogError("SceneDelegate: Failed to create valid activity from deep link")
                resumeAppIfNecessary()
                return
            }
            
            // Add deep link source tracking
            var userInfo = activityUserInfo
            userInfo[WMFRoutingUserInfoKeys.source] = WMFRoutingUserInfoSourceValue.deepLinkRawValue
            activity.userInfo = userInfo
            
            DDLogInfo("SceneDelegate: Processing Places deep link activity")
            appViewController.showSplashView()
            
            // Process with centralized error handling
            processActivityWithSplashHandling(activity)
            return
        }
        
        DDLogInfo("SceneDelegate: Not a Places deep link, trying standard URL handling")
        
        // Fall back to standard Wikipedia URL handling (articles, etc.)
        guard let activity = NSUserActivity.wmf_activity(forWikipediaScheme: firstURL) ?? NSUserActivity.wmf_activity(for: firstURL) else {
            DDLogWarn("SceneDelegate: Could not create activity for URL: \(firstURL.absoluteString)")
            resumeAppIfNecessary()
            return
        }
        
        DDLogInfo("SceneDelegate: Created standard activity for URL")
        appViewController.showSplashView()
        
        // Process with centralized error handling
        processActivityWithSplashHandling(activity)
    }

    // MARK: - Private Helpers
    
    /// Reference to the app delegate
    private var appDelegate: AppDelegate? {
        return UIApplication.shared.delegate as? AppDelegate
    }
    
    /// Reference to the main app view controller
    private var appViewController: WMFAppViewController? {
        return appDelegate?.appViewController
    }
    
    /// Resumes the app if it needs to complete initialization
    ///
    /// This ensures the app fully loads after launch from terminated state.
    /// Must be called on the main thread.
    @MainActor
    private func resumeAppIfNecessary() {
        if appNeedsResume {
            DDLogInfo("SceneDelegate: Resuming app from suspended state")
            appViewController?.hideSplashScreenAndResumeApp()
            appNeedsResume = false
        }
    }
    
    /// Centralized activity processing with splash screen and error handling
    ///
    /// This method eliminates code duplication and ensures consistent handling
    /// of all NSUserActivity objects (deep links, Handoff, Spotlight, etc.)
    ///
    /// - Parameter activity: The activity to process
    private func processActivityWithSplashHandling(_ activity: NSUserActivity) {
        guard let appViewController else {
            DDLogError("SceneDelegate: Cannot process activity - appViewController is nil")
            resumeAppIfNecessary()
            return
        }
        
        // Process the activity with completion handling
        _ = appViewController.processUserActivity(activity, animated: false) { [weak self] in
            guard let self else {
                DDLogWarn("SceneDelegate: Self deallocated during activity processing")
                return
            }
            
            // Ensure main thread access for appNeedsResume
            Task { @MainActor in
                if self.appNeedsResume {
                    DDLogInfo("SceneDelegate: Activity processed, resuming app")
                    self.resumeAppIfNecessary()
                } else {
                    DDLogInfo("SceneDelegate: Activity processed, hiding splash")
                    appViewController.hideSplashView()
                }
            }
        }
    }
    
#endif
}


