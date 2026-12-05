import Foundation

/// Lexical scan for postfix `!` force-unwraps in production sources (`!=`, prefix `!`, comments, and strings ignored).
enum ForceUnwrapScan {
    static func findings(_ files: [(name: String, text: String)]) -> [String] {
        var result: [String] = []
        for file in files {
            let blanked = Array(blankCommentsAndStrings(file.text).unicodeScalars)
            var line = 1
            for i in blanked.indices {
                if blanked[i] == "\n" {
                    line += 1
                    continue
                }
                guard blanked[i] == "!" else { continue }
                let next: Unicode.Scalar? = i + 1 < blanked.count ? blanked[i + 1] : nil
                guard next != "=" else { continue }
                let before: Unicode.Scalar? = i > 0 ? blanked[i - 1] : nil
                if let before, isIdentifier(before) || before == ")" || before == "]" || before == ">" {
                    result.append("\(file.name):\(line): force unwrap `!`")
                }
            }
        }
        return result
    }

    private static func isIdentifier(_ s: Unicode.Scalar) -> Bool {
        s.properties.isAlphabetic || s.properties.numericType != nil || s == "_"
    }

    private static func blankCommentsAndStrings(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        out.reserveCapacity(chars.count)
        var i = 0
        while i < chars.count {
            if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                while i < chars.count, chars[i] != "\n" {
                    out.append(" ")
                    i += 1
                }
                continue
            }
            if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                out.append("  ")
                i += 2
                var depth = 1
                while i + 1 < chars.count, depth > 0 {
                    if chars[i] == "/", chars[i + 1] == "*" {
                        depth += 1
                        out.append("  ")
                        i += 2
                    } else if chars[i] == "*", chars[i + 1] == "/" {
                        depth -= 1
                        out.append("  ")
                        i += 2
                    } else {
                        out.append(chars[i] == "\n" ? "\n" : " ")
                        i += 1
                    }
                }
                continue
            }
            if chars[i] == "\"" {
                out.append(" ")
                i += 1
                while i < chars.count {
                    if chars[i] == "\\" {
                        out.append("  ")
                        i += 2
                        continue
                    }
                    if chars[i] == "\"" {
                        out.append(" ")
                        i += 1
                        break
                    }
                    out.append(chars[i] == "\n" ? "\n" : " ")
                    i += 1
                }
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }
}
