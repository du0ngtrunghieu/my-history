import Foundation

/// Stakes, buy-in, and dual Chip ($) / VND (₫ / k) formatting for the $5/$10 home game.
/// 1 Buy-in = 1,000 chips ($1,000) = 20,000 VND (20k), so $1 = 20 VND and 100 BB = $1,000 = 20k.
public enum PokerCurrency {
    public static let smallBlind: Int = 5
    public static let bigBlind: Int = 10
    public static let buyInChips: Int = 1_000
    public static let buyInVND: Int = 20_000
    public static let vndPerChip: Int = 20

    public static func chipsToVND(_ chips: Int) -> Int {
        chips * vndPerChip
    }

    public static func chipsToBB(_ chips: Int) -> Double {
        Double(chips) / Double(bigBlind)
    }

    public static func formatChips(_ chips: Int, signed: Bool = false) -> String {
        let absVal = abs(chips)
        let formatted = formatGroupedInteger(absVal)
        if chips < 0 {
            return "-$\(formatted)"
        }
        return signed && chips > 0 ? "+$\(formatted)" : "$\(formatted)"
    }

    public static func formatVND(_ vnd: Int, compact: Bool = true, signed: Bool = false) -> String {
        let absVal = abs(vnd)
        let prefix = vnd < 0 ? "-" : (signed && vnd > 0 ? "+" : "")
        if compact {
            if absVal < 1_000 {
                return "\(prefix)\(absVal)₫"
            }
            let kValue = Double(absVal) / 1_000.0
            if absVal % 1_000 == 0 {
                return "\(prefix)\(Int(kValue))k"
            }
            if (absVal * 10) % 1_000 == 0 {
                return "\(prefix)\(String(format: "%.1f", kValue))k"
            }
            return "\(prefix)\(String(format: "%.2f", kValue))k"
        } else {
            return "\(prefix)\(formatGroupedInteger(absVal))₫"
        }
    }

    public static func formatDual(_ chips: Int, signed: Bool = false, compactVND: Bool = true) -> String {
        let chipText = formatChips(chips, signed: signed)
        let vndText = formatVND(chipsToVND(chips), compact: compactVND, signed: signed)
        return "\(chipText) (\(vndText))"
    }

    public static func formatBB(_ chips: Int, signed: Bool = false) -> String {
        let bb = chipsToBB(chips)
        return formatBBValue(bb, signed: signed)
    }

    public static func formatBBValue(_ bb: Double, signed: Bool = false) -> String {
        let absBB = abs(bb)
        let prefix = bb < -0.005 ? "-" : (signed && bb > 0.005 ? "+" : "")
        let roundedInt = absBB.rounded()
        if abs(absBB - roundedInt) < 0.05 {
            return "\(prefix)\(Int(roundedInt)) BB"
        }
        return "\(prefix)\(String(format: "%.1f", absBB)) BB"
    }

    private static func formatGroupedInteger(_ value: Int) -> String {
        let str = String(value)
        guard str.count > 3 else { return str }
        var result = ""
        var count = 0
        for ch in str.reversed() {
            if count > 0 && count % 3 == 0 {
                result.append(",")
            }
            result.append(ch)
            count += 1
        }
        return String(result.reversed())
    }
}
