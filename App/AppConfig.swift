import Foundation

struct AppConfig {
    let useMockServices: Bool
    let analyzePracticeURL: URL?
    let detailedInsightsURL: URL?
    let healthCheckURL: URL?
    let privacyPolicyURL: URL?
    let termsURL: URL?
    let supportURL: URL?
    let revenueCatAPIKey: String?

    static func load() -> AppConfig {
        let useMock = (Bundle.main.object(forInfoDictionaryKey: "USE_MOCK_SERVICES") as? Bool) ?? true
        let analyzePracticeURLString = Bundle.main.object(forInfoDictionaryKey: "ANALYZE_PRACTICE_URL") as? String
        let detailedInsightsURLString = Bundle.main.object(forInfoDictionaryKey: "DETAILED_INSIGHTS_URL") as? String
        let healthCheckURLString = Bundle.main.object(forInfoDictionaryKey: "HEALTH_CHECK_URL") as? String
        let privacyURLString = Bundle.main.object(forInfoDictionaryKey: "PRIVACY_POLICY_URL") as? String
        let termsURLString = Bundle.main.object(forInfoDictionaryKey: "TERMS_URL") as? String
        let supportURLString = Bundle.main.object(forInfoDictionaryKey: "SUPPORT_URL") as? String
        let revenueCatAPIKey = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_API_KEY") as? String

        return AppConfig(
            useMockServices: useMock,
            analyzePracticeURL: analyzePracticeURLString.flatMap(URL.init(string:)),
            detailedInsightsURL: detailedInsightsURLString.flatMap(URL.init(string:)),
            healthCheckURL: healthCheckURLString.flatMap(URL.init(string:)),
            privacyPolicyURL: privacyURLString.flatMap(URL.init(string:)),
            termsURL: termsURLString.flatMap(URL.init(string:)),
            supportURL: supportURLString.flatMap(URL.init(string:)),
            revenueCatAPIKey: revenueCatAPIKey
        )
    }
}
