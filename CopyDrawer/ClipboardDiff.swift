import Foundation

enum DiffPolarity: String, Equatable {
    case same
    case added
    case removed
}

struct DiffLine: Equatable {
    var polarity: DiffPolarity
    var text: String
}

/// Line-level diff of two text clips. No third-party library; uses an LCS
/// table that is fast enough for ordinary clipboard sizes.
enum ClipboardDiff {

    static let lineCap = 2000

    static func splitLines(_ text: String) -> [String] {
        if text.isEmpty { return [] }
        return text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    static func lines(of a: String, against b: String) -> [DiffLine] {
        var left = splitLines(a)
        var right = splitLines(b)
        if left.count > lineCap { left = Array(left.prefix(lineCap)) }
        if right.count > lineCap { right = Array(right.prefix(lineCap)) }
        return lcs(left, right)
    }

    /// Word-level diff, used when both clips are a single line.
    static func words(of a: String, against b: String) -> [DiffLine] {
        let left = a.split(omittingEmptySubsequences: false, whereSeparator: { $0.isWhitespace }).map(String.init)
        let right = b.split(omittingEmptySubsequences: false, whereSeparator: { $0.isWhitespace }).map(String.init)
        return lcs(left, right)
    }

    static func preferred(of a: String, against b: String) -> [DiffLine] {
        let left = splitLines(a)
        let right = splitLines(b)
        if left.count <= 1, right.count <= 1 {
            return words(of: a, against: b)
        }
        return lines(of: a, against: b)
    }

    private static func lcs(_ a: [String], _ b: [String]) -> [DiffLine] {
        let m = a.count
        let n = b.count
        if m == 0, n == 0 { return [] }
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        if m > 0, n > 0 {
            for i in 0..<m {
                for j in 0..<n {
                    if a[i] == b[j] {
                        dp[i + 1][j + 1] = dp[i][j] + 1
                    } else {
                        dp[i + 1][j + 1] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }
        var i = m
        var j = n
        var rev: [DiffLine] = []
        rev.reserveCapacity(m + n)
        while i > 0 || j > 0 {
            if i > 0, j > 0, a[i - 1] == b[j - 1] {
                rev.append(DiffLine(polarity: .same, text: a[i - 1]))
                i -= 1
                j -= 1
            } else if j > 0, (i == 0 || dp[i][j - 1] >= dp[i - 1][j]) {
                rev.append(DiffLine(polarity: .added, text: b[j - 1]))
                j -= 1
            } else {
                rev.append(DiffLine(polarity: .removed, text: a[i - 1]))
                i -= 1
            }
        }
        return rev.reversed()
    }
}
