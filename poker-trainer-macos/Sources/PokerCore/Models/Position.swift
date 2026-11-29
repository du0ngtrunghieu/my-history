import Foundation

/// Full-ring table sizes supported by the user's home game.
public enum TableSize: Int, CaseIterable, Codable, Sendable, Identifiable {
    case eight = 8
    case nine = 9
    case ten = 10

    public var id: Int { rawValue }

    public var displayName: String {
        "\(rawValue) người"
    }
}

public enum PositionGroup: String, Codable, Sendable {
    case early
    case middle
    case late
    case blinds

    public var vietnameseName: String {
        switch self {
        case .early: "Đầu bàn (EP)"
        case .middle: "Giữa bàn (MP)"
        case .late: "Cuối bàn (LP)"
        case .blinds: "Mù (Blinds)"
        }
    }
}

/// Poker table positions for 2-max through 10-max.
public enum Position: String, CaseIterable, Codable, Sendable, Hashable {
    case btn = "BTN"
    case sb = "SB"
    case bb = "BB"
    case utg = "UTG"
    case utg1 = "UTG+1"
    case utg2 = "UTG+2"
    case mp = "MP"
    case lj = "LJ"
    case hj = "HJ"
    case co = "CO"

    public var shortName: String { rawValue }

    public var vietnameseDescription: String {
        switch self {
        case .btn: "Nút Dealer (BTN) — Vị trí đẹp nhất"
        case .sb: "Small Blind (SB) — Mù nhỏ $5 (100₫)"
        case .bb: "Big Blind (BB) — Mù lớn $10 (200₫)"
        case .utg: "Under The Gun (UTG) — Hành động đầu tiên"
        case .utg1: "UTG+1 — Vị trí đầu bàn"
        case .utg2: "UTG+2 — Vị trí đầu/giữa bàn"
        case .mp: "Middle Position (MP) — Giữa bàn"
        case .lj: "Lojack (LJ) — Giữa bàn"
        case .hj: "Hijack (HJ) — Chuẩn bị cuối bàn"
        case .co: "Cutoff (CO) — Cuối bàn, sát BTN"
        }
    }

    public var group: PositionGroup {
        switch self {
        case .utg, .utg1, .utg2: .early
        case .mp, .lj, .hj: .middle
        case .co, .btn: .late
        case .sb, .bb: .blinds
        }
    }

    /// Postflop acting order index (0 acts earliest postflop, 9 acts last = BTN).
    public var postflopOrderRank: Int {
        switch self {
        case .sb: 0
        case .bb: 1
        case .utg: 2
        case .utg1: 3
        case .utg2: 4
        case .mp: 5
        case .lj: 6
        case .hj: 7
        case .co: 8
        case .btn: 9
        }
    }

    /// Returns true if `hero` acts after `opponent` postflop.
    public static func isInPosition(hero: Position, vs opponent: Position) -> Bool {
        hero.postflopOrderRank > opponent.postflopOrderRank
    }

    /// Clockwise sequence of positions starting from the Button for any active player count `2...10`.
    public static func positionsClockwiseFromButton(playerCount: Int) -> [Position] {
        switch playerCount {
        case 2:
            return [.btn, .bb] // In Heads-up, BTN posts SB and acts first preflop
        case 3:
            return [.btn, .sb, .bb]
        case 4:
            return [.btn, .sb, .bb, .co]
        case 5:
            return [.btn, .sb, .bb, .utg, .co]
        case 6:
            return [.btn, .sb, .bb, .utg, .hj, .co]
        case 7:
            return [.btn, .sb, .bb, .utg, .lj, .hj, .co]
        case 8:
            return [.btn, .sb, .bb, .utg, .utg1, .lj, .hj, .co]
        case 9:
            return [.btn, .sb, .bb, .utg, .utg1, .utg2, .lj, .hj, .co]
        default:
            return [.btn, .sb, .bb, .utg, .utg1, .utg2, .mp, .lj, .hj, .co]
        }
    }

    /// Positions selectable in the 13x13 preflop range chart for a given table size.
    public static func rfiPositions(for tableSize: TableSize) -> [Position] {
        switch tableSize {
        case .eight:
            return [.utg, .utg1, .lj, .hj, .co, .btn, .sb]
        case .nine:
            return [.utg, .utg1, .utg2, .lj, .hj, .co, .btn, .sb]
        case .ten:
            return [.utg, .utg1, .utg2, .mp, .lj, .hj, .co, .btn, .sb]
        }
    }
}
