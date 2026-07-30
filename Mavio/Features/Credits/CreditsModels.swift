import Foundation

enum CreditsBenefitKind: String, CaseIterable, Sendable {
    case aiCoach
    case highlightReels
    case cloudStorage
    case swag
    case ballMachine
}

struct CreditsBenefit: Identifiable, Equatable, Sendable {
    let kind: CreditsBenefitKind
    let title: String

    var id: CreditsBenefitKind { kind }

    static let designValues = [
        CreditsBenefit(kind: .aiCoach, title: "AI Coach analysis - coming soon"),
        CreditsBenefit(
            kind: .highlightReels,
            title: "Social-ready highlight reels - coming soon"
        ),
        CreditsBenefit(
            kind: .cloudStorage,
            title: "Extra cloud storage - coming soon"
        ),
        CreditsBenefit(kind: .swag, title: "Redeem for Volosophy swag"),
        CreditsBenefit(
            kind: .ballMachine,
            title: "Early access to the Volos ball machine"
        )
    ]
}

enum CreditsHistoryKind: Sendable {
    case dailyCheckIn
    case friendJoined
}

struct CreditsHistoryRecord: Identifiable, Equatable, Sendable {
    let id: String
    let delta: Int64
    let reason: String
    let description: String
    let balanceAfter: Int64
    let createdAt: Date

    var kind: CreditsHistoryKind? {
        switch reason {
        case "daily_check_in":
            .dailyCheckIn
        case "signup", "invite_redeemed", "invite_rewarded":
            .friendJoined
        default:
            nil
        }
    }

    var deltaText: String {
        CreditsDeltaFormatter.string(for: delta)
    }
}

struct CreditsHistorySection: Identifiable, Equatable, Sendable {
    let day: Date
    let title: String
    let records: [CreditsHistoryRecord]

    var id: Date { day }
}

enum CreditsDeltaFormatter {
    static func string(for delta: Int64) -> String {
        delta > 0 ? "+\(delta)" : String(delta)
    }
}
