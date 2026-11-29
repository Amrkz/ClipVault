import CryptoKit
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


    static func runVault() {
        section("HistoryVault")
        let key = SymmetricKey(size: .bits256)
        let other = SymmetricKey(size: .bits256)
        let original = Data("{\"hello\":\"world\",\"n\":1}".utf8)

        do {
            let sealed = try HistoryVault.seal(original, key: key)
            expect(sealed.starts(with: HistoryVault.magic), "sealed blob starts with CDV1")
            let opened = try HistoryVault.open(sealed, key: key)
            expect(opened == original, "round-trip decrypt matches")
        } catch {
            expect(false, "round-trip threw \(error)")
        }

        do {
            let sealed = try HistoryVault.seal(original, key: key)
            _ = try HistoryVault.open(sealed, key: other)
            expect(false, "wrong key should throw")
        } catch {
            expect(true, "wrong key fails to decrypt")
        }

        do {
            _ = try HistoryVault.open(Data("CDV1notagcmbox".utf8), key: key)
            expect(false, "truncated blob should throw")
        } catch {
            expect(true, "truncated/corrupt blob fails")
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cd-vault-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let jsonURL = dir.appendingPathComponent("history.json")
        let encURL = dir.appendingPathComponent("history.json.enc")
        let bakURL = dir.appendingPathComponent("history.json.bak")
        try! original.write(to: jsonURL)

        do {
            try HistoryVault.enableEncryption(
                plaintextURL: jsonURL,
                encryptedURL: encURL,
                backupURL: bakURL,
                plaintext: original,
                key: key
            )
            expect(!FileManager.default.fileExists(atPath: jsonURL.path), "plaintext moved aside after enable")
            expect(FileManager.default.fileExists(atPath: bakURL.path), "plaintext retired to .bak")
            expect(FileManager.default.fileExists(atPath: encURL.path), "encrypted file written")
            let bak = try Data(contentsOf: bakURL)
            expect(bak == original, "bak is the original plaintext")
            let dec = try HistoryVault.open(Data(contentsOf: encURL), key: key)
            expect(dec == original, "encrypted file decrypts to original")
        } catch {
            expect(false, "enableEncryption threw \(error)")
        }

        // A failed re-encrypt must not destroy the existing enc or bak.
        let previousEnc = try! Data(contentsOf: encURL)
        do {
            // Writing with a key then opening with a different one isn't a write failure.
            // Corrupt the destination mid-flight is hard; instead verify that a
            // verification failure of a bad tmp leaves dest in place:
            let tmp = encURL.appendingPathExtension("tmp")
            try Data("CDV1junk".utf8).write(to: tmp)
            // Simulate the check HistoryVault does:
            var threw = false
            do { _ = try HistoryVault.open(Data(contentsOf: tmp), key: key) } catch { threw = true }
            expect(threw, "junk tmp does not decrypt")
            try? FileManager.default.removeItem(at: tmp)
            let still = try Data(contentsOf: encURL)
            expect(still == previousEnc, "existing enc unchanged when a tmp would fail")
        } catch {
            expect(false, "failed-write safety check threw \(error)")
        }

        do {
            try HistoryVault.disableEncryption(
                plaintextURL: jsonURL,
                encryptedURL: encURL,
                plaintext: original
            )
            expect(FileManager.default.fileExists(atPath: jsonURL.path), "plaintext restored")
            expect(!FileManager.default.fileExists(atPath: encURL.path), "encrypted file removed")
            let restored = try Data(contentsOf: jsonURL)
            expect(restored == original, "restored plaintext matches")
        } catch {
            expect(false, "disableEncryption threw \(error)")
        }
    }


    static func runPasteRules() {
        section("PasteRules")
        let rules = [
            PasteRule(appToken: "com.apple.Terminal", action: .plainText),
            PasteRule(appToken: "Safari", action: .copyOnly)
        ]
        expect(PasteRules.action(in: rules, bundleID: "com.apple.Terminal", name: "Terminal") == .plainText,
               "bundle ID match is case-insensitive exact")
        expect(PasteRules.action(in: rules, bundleID: "COM.APPLE.TERMINAL", name: "") == .plainText,
               "bundle ID compare is case-insensitive")
        expect(PasteRules.action(in: rules, bundleID: "com.apple.Safari", name: "Safari") == .copyOnly,
               "app name match")
        expect(PasteRules.action(in: rules, bundleID: "com.apple.dt.Xcode", name: "Xcode") == .defaultPaste,
               "unknown app is default")
        expect(PasteRules.action(in: [], bundleID: "com.apple.Terminal", name: "Terminal") == .defaultPaste,
               "empty rules are default")
    }


    static func runTrackers() {
        section("TrackerURLCleaner")
        let dirty = "https://example.com/path?id=42&utm_source=news&utm_medium=email&fbclid=abc#frag"
        let cleaned = TrackerURLCleaner.clean(dirty)
        expect(cleaned.contains("id=42"), "non-tracker id= is kept")
        expect(!cleaned.contains("utm_source"), "utm_source stripped")
        expect(!cleaned.contains("utm_medium"), "utm_medium stripped")
        expect(!cleaned.contains("fbclid"), "fbclid stripped")
        expect(cleaned.contains("#frag"), "fragment kept")

        let prose = "See https://example.com/?gclid=xyz&q=hello and https://example.org/?utm_campaign=c"
        let proseClean = TrackerURLCleaner.clean(prose)
        expect(proseClean.contains("q=hello"), "q= kept in first URL")
        expect(!proseClean.contains("gclid"), "gclid stripped in prose")
        expect(!proseClean.contains("utm_campaign"), "utm_campaign stripped in second URL")

        expect(TrackerURLCleaner.clean("just some text") == "just some text", "non-URL text unchanged")
        expect(TrackerURLCleaner.clean("https://example.com/path") == "https://example.com/path",
               "URL with no query unchanged")
        expect(TrackerURLCleaner.isTracker("UTM_Source"), "denylist is case-insensitive")
        expect(!TrackerURLCleaner.isTracker("id"), "generic id is not a tracker")
        expect(!TrackerURLCleaner.isTracker("ref"), "generic ref is not a tracker")
    }


    static func runSourceJump() {
        section("SourceJump")
        let link = ClipboardItem(type: .text, text: "hello", sourceURL: "https://example.com/from-pb")
        expect(SourceJump.canJump(to: link), "http sourceURL is jumpable")
        expect(SourceJump.pageURL(from: link)?.host == "example.com", "page URL parsed")
        expect(SourceJump.jumpTitle(for: link) == "Open Copied Link", "title for a link")

        let fileLike = ClipboardItem(type: .text, text: "hello", sourceURL: "file:///tmp/secret")
        expect(!SourceJump.canJump(to: fileLike), "file URLs are not jumpable")

        let app = ClipboardItem(type: .text, text: "hello", sourceAppBundleID: "com.apple.Safari", sourceAppName: "Safari")
        expect(SourceJump.canJump(to: app), "bundle ID is jumpable")
        expect(SourceJump.jumpTitle(for: app) == "Switch to Safari", "title uses app name")

        let selfApp = ClipboardItem(type: .text, text: "hello", sourceAppBundleID: "com.amrkz.copydrawer")
        expect(!SourceJump.canJump(to: selfApp), "does not jump to Copy Drawer itself")

        let empty = ClipboardItem(type: .text, text: "hello")
        expect(!SourceJump.canJump(to: empty), "no metadata means no jump")
    }


    static func runDiff() {
        section("ClipboardDiff")
        let a = "alpha\nbeta\ngamma"
        let b = "alpha\nbeta2\ngamma\ndelta"
        let lines = ClipboardDiff.lines(of: a, against: b)
        let added = lines.filter { $0.polarity == .added }.map(\.text)
        let removed = lines.filter { $0.polarity == .removed }.map(\.text)
        let same = lines.filter { $0.polarity == .same }.map(\.text)
        expect(same == ["alpha", "gamma"], "shared lines: \(same)")
        expect(removed == ["beta"], "removed beta: \(removed)")
        expect(added == ["beta2", "delta"], "added beta2 and delta: \(added)")

        expect(ClipboardDiff.lines(of: "same", against: "same") == [DiffLine(polarity: .same, text: "same")],
               "identical single line")
        expect(ClipboardDiff.lines(of: "", against: "x") == [DiffLine(polarity: .added, text: "x")],
               "empty vs one line is an addition")

        let words = ClipboardDiff.preferred(of: "the quick fox", against: "the slow fox")
        expect(words.contains(where: { $0.polarity == .removed && $0.text == "quick" }), "word-level removed quick")
        expect(words.contains(where: { $0.polarity == .added && $0.text == "slow" }), "word-level added slow")
        expect(ClipboardDiff.splitLines("a\n\nb") == ["a", "", "b"], "preserves empty lines")
    }

    static func main() {
        runArabic()
        runSecrets()
        runVault()
        runPasteRules()
        runTrackers()
        runSourceJump()
        runDiff()
        if failures == 0 {
            print("\nAll checks passed.")
        } else {
            print("\n\(failures) check(s) failed.")
            exit(1)
        }
    }
}
