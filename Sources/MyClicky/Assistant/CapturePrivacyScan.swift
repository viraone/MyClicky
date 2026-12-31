import Foundation
import CoreGraphics
import Vision

enum CapturePrivacyScan {
    static func privateRanges(in text: String) -> [Range<String.Index>] {
        var all: [Range<String.Index>] = []

        let patterns: [(String, Bool)] = [
            (#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, true),
            (#"(?<![0-9])(\+?1[ .-]?)?(\([0-9]{3}\)|[0-9]{3})[ .-]?[0-9]{3}[ .-][0-9]{4}(?![0-9])"#, false),
            (#"(sk-|sk_live_|sk_test_|ghp_|github_pat_|AKIA|AIza|xoxb-|xoxp-)[A-Za-z0-9_\-]{10,}"#, false),
            (#"(?<![0-9])[0-9]{3}-[0-9]{2}-[0-9]{4}(?![0-9])"#, false),
            (#"(?<![0-9])(?:[0-9][ -]?){12,15}[0-9](?![0-9])"#, false),
            (#"(?<![0-9])[0-9]{1,6} (?:[A-Z0-9][A-Za-z0-9.]* ){0,3}[A-Z0-9][A-Za-z0-9]* (?:Street|St|Avenue|Ave|Road|Rd|Boulevard|Blvd|Drive|Dr|Lane|Ln|Way|Court|Ct|Place|Pl)\b\.?"#, false),
            (#"(?:password|passwd|secret|token|api[_ -]?key)\s*[:=]\s*(\S+)"#, true),
        ]

        for (pattern, caseInsensitive) in patterns {
            var opts: NSRegularExpression.Options = [.anchorsMatchLines]
            if caseInsensitive {
                opts.insert(.caseInsensitive)
            }
            guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else {
                continue
            }
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            let matches = regex.matches(in: text, range: nsRange)
            for match in matches {
                if pattern.contains(#"(?:[0-9][ -]?){12,15}"#) {
                    guard let r = Range(match.range, in: text),
                          luhnCheck(String(text[r])) else {
                        continue
                    }
                    all.append(r)
                } else if pattern.contains(#"(?:password|passwd|secret|token|api[_ -]?key)"#) {
                    guard match.numberOfRanges > 1,
                          let r = Range(match.range(at: 1), in: text) else {
                        continue
                    }
                    all.append(r)
                } else {
                    if let r = Range(match.range, in: text) {
                        all.append(r)
                    }
                }
            }
        }

        all.sort { $0.lowerBound < $1.lowerBound }

        var merged: [Range<String.Index>] = []
        for range in all {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                if range.upperBound > last.upperBound {
                    merged[merged.count - 1] = last.lowerBound..<range.upperBound
                }
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    static func normalizedRect(fromVision box: CGRect) -> CGRect {
        CGRect(
            x: box.minX,
            y: 1 - box.maxY,
            width: box.width,
            height: box.height
        )
    }

    static func privateRects(in image: CGImage) async -> [CGRect] {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false

            do {
                try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                var rects: [CGRect] = []
                for observation in observations {
                    guard let candidate = observation.topCandidates(1).first else {
                        continue
                    }
                    let ranges = privateRanges(in: candidate.string)
                    for range in ranges {
                        guard let box = try? candidate.boundingBox(for: range) else {
                            continue
                        }
                        var rect = normalizedRect(fromVision: box.boundingBox)
                        rect = rect.insetBy(dx: -0.004, dy: -0.004)
                        rect = rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                        rects.append(rect)
                    }
                }
                return rects
            } catch {
                return []
            }
        }.value
    }

    private static func luhnCheck(_ string: String) -> Bool {
        let digits = string.filter { $0.isNumber }
        guard digits.count >= 13 else { return false }
        var sum = 0
        let reversed = Array(digits.reversed())
        for (index, char) in reversed.enumerated() {
            guard let digit = char.wholeNumberValue else { return false }
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }
}
