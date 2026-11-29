import Foundation

/// Command-line checks for pure Copy Drawer helpers.
/// Build (from src/):
///   swiftc -o /tmp/copydrawer-harness tools/FeatureHarness.swift CopyDrawer/SearchNormalizer.swift [other sources…]

@main
enum FeatureHarness {
    static var failures = 0

    static func expect(_ cond: @autoclosure () -> Bool, _ message: String) {
        if cond() {
            print("ok  — \(message)")
        } else {
            failures += 1
            print("FAIL — \(message)")
        }
    }

    static func section(_ title: String) {
        print("\n== \(title) ==")
    }

    static func matches(_ text: String, query: String) -> Bool {
        let q = SearchNormalizer.normalize(query)
        guard !q.isEmpty else { return true }
        let haystack = SearchNormalizer.normalize(text)
        if haystack.contains(q) { return true }
        var hayIndex = haystack.startIndex
        for ch in q {
            guard let found = haystack[hayIndex...].firstIndex(of: ch) else { return false }
            hayIndex = haystack.index(after: found)
        }
        return true
    }

    static func runArabic() {
        section("SearchNormalizer")

        let tashkeet = "مَرْحَباً"
        expect(SearchNormalizer.normalize(tashkeet) == SearchNormalizer.normalize("مرحبا"),
               "tashkeet folds away: \(SearchNormalizer.normalize(tashkeet))")

        expect(SearchNormalizer.normalize("أحمد") == SearchNormalizer.normalize("احمد"),
               "hamza-alef أ folds to ا")
        expect(SearchNormalizer.normalize("إحسان") == SearchNormalizer.normalize("احسان"),
               "kasra-alef إ folds to ا")
        expect(SearchNormalizer.normalize("آمن") == SearchNormalizer.normalize("امن"),
               "madda-alef آ folds to ا")

        expect(SearchNormalizer.normalize("مدرسة") == SearchNormalizer.normalize("مدرسه"),
               "taa marbuta ة folds to ه")
        expect(SearchNormalizer.normalize("على") == SearchNormalizer.normalize("علي"),
               "alef maqsura ى folds to ي")
        expect(SearchNormalizer.normalize("فارسی") == SearchNormalizer.normalize("فارسي"),
               "Persian yeh ی folds to ي")
        expect(SearchNormalizer.normalize("کتاب") == SearchNormalizer.normalize("كتاب"),
               "Persian keheh ک folds to ك")

        expect(SearchNormalizer.normalize("شــــكر") == SearchNormalizer.normalize("شكر"),
               "tatweel is ignored")

        expect(SearchNormalizer.normalize("١٢٣") == "123",
               "Arabic-Indic digits fold to ASCII")
        expect(SearchNormalizer.normalize("۴۵") == "45",
               "Eastern Arabic-Indic digits fold to ASCII")

        let cafe = SearchNormalizer.normalize("Café")
        expect(cafe == "cafe", "Latin diacritics fold: \(cafe)")

        expect(SearchNormalizer.hasStrongRTL("مرحبا بالعالم"), "Arabic is RTL")
        expect(SearchNormalizer.hasStrongRTL("שלום"), "Hebrew is RTL")
        expect(!SearchNormalizer.hasStrongRTL("Hello world"), "Latin is not RTL")
        expect(!SearchNormalizer.hasStrongRTL("123"), "digits alone are not RTL")
        expect(!SearchNormalizer.hasStrongRTL("ABC مرحبا"),
               "first strong letter A is LTR even if Arabic follows")
        expect(SearchNormalizer.hasStrongRTL("مرحبا ABC"),
               "first strong Arabic letter is RTL even if Latin follows")

        expect(matches("مَرْحَباً بكم", query: "مرحبا"), "search without tashkeet hits vocalized text")
        expect(matches("أحمد منصور", query: "احمد"), "search with bare alef hits hamza-alef")
        expect(matches("Hello Café", query: "cafe"), "search cafe hits Café")
        expect(!matches("مرحبا", query: "xyz"), "non-matching query fails")
    }


    static func runSecrets() {
        section("SecretDetector")

        expect(SecretDetector.detect("hello world") == nil, "plain prose is not a secret")
        expect(SecretDetector.detect("AKIAIOSFODNN7EXAMPLE") == .awsAccessKey, "AWS example access key")
        expect(SecretDetector.detect("prefix AKIAIOSFODNN7EXAMPLE suffix") == .awsAccessKey, "AWS key inside text")
        expect(SecretDetector.detect("ghp_abcdefghijklmnopqrstuvwxyz0123456789") == .githubToken, "GitHub ghp_ token")
        expect(SecretDetector.detect("github_pat_abcdefghijklmnopqrstuvwxyz012345") == .githubToken, "GitHub fine-grained pat")
        expect(SecretDetector.detect("xoxb-1234567890-abcdefghij") == .slackToken, "Slack bot token")
        expect(SecretDetector.detect("sk_live_abcdefghijklmnopqrstuv") == .stripeKey, "Stripe live secret")
        expect(SecretDetector.detect("sk_test_abcdefghijklmnopqrstuv") == .stripeKey, "Stripe test secret")
        let jwt = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.signaturexx"
        expect(SecretDetector.detect(jwt) == .jwt, "JWT")
        expect(SecretDetector.detect("AIzaSyA-abcdefghijklmnopqrstuvwxyz12345") == .googleAPIKey, "Google API key length")
        let pem = "-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA0l8\n-----END RSA PRIVATE KEY-----"
        expect(SecretDetector.detect(pem) == .privateKey, "PEM private key")
        expect(SecretDetector.detect("-----BEGIN CERTIFICATE-----\nabc\n-----END CERTIFICATE-----") == nil,
               "a certificate alone is not a private key")

        let mask = SecretDetector.maskedPreview("AKIAIOSFODNN7EXAMPLE")
        expect(mask.contains("••••"), "mask uses bullets")
        expect(!mask.contains("AKIA"), "mask does not include the key")
        expect(mask.contains("20 characters"), "mask mentions length")
    }

    static func main() {
        runArabic()
        runSecrets()
        if failures == 0 {
            print("\nAll checks passed.")
        } else {
            print("\n\(failures) check(s) failed.")
            exit(1)
        }
    }
}
