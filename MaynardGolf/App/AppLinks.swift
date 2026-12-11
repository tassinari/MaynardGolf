//
//  AppLinks.swift
//  MaynardGolf
//

import Foundation

/// The app's outside links and support address, in one place rather than inline in views (SET-AB-07).
enum AppLinks {
    /// Settings' explicit review action opens the App Store's write-review page (SET-AB-03, #429).
    static let rateApp = URL(string: "https://apps.apple.com/app/id6737635348?action=write-review")!
    /// Public source repository, linked from Settings.
    static let sourceCode = URL(string: "https://github.com/tassinari/MaynardGolf")!
    /// Where Send feedback writes to (SET-AB-04).
    static let supportEmail = "tassinari@icloud.com"
    /// The privacy policy, opened in the in-app browser (SET-AB-05).
    static let privacyPolicy = URL(string: "https://maynardgolf.tassinari.org/privacy")!
    /// Apple's WeatherKit legal attribution page, required wherever weather data is shown (SET-AB-09).
    static let weatherAttribution = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!
    /// The OpenGolf course data's home, which its ODbL licence asks the app to credit (SET-AB-10, 20-course-search §1).
    static let openGolf = URL(string: "https://opengolfapi.org")!

    /// A `mailto:` link to the support address with a subject and body, for when Mail isn't set up for the
    /// in-app composer (SET-AB-04).
    static func feedbackMailto(subject: String, body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url
    }
}
