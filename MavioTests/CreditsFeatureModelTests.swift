import Foundation
import XCTest
@testable import Mavio

final class CreditsFeatureModelTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!
        return value
    }

    func testBenefitCopyAndDeltaFormatting() {
        XCTAssertEqual(
            CreditsBenefit.designValues.map(\.title),
            [
                "AI Coach analysis - coming soon",
                "Social-ready highlight reels - coming soon",
                "Extra cloud storage - coming soon",
                "Redeem for Volosophy swag",
                "Early access to the Volos ball machine"
            ]
        )
        XCTAssertEqual(CreditsDeltaFormatter.string(for: 10), "+10")
        XCTAssertEqual(CreditsDeltaFormatter.string(for: -10), "-10")
        XCTAssertEqual(CreditsDeltaFormatter.string(for: 0), "0")
    }

    func testDesignMockUsesFiftyItemCursorPages() async throws {
        let source = CreditsDesignMockDataSource(calendar: calendar)

        let balance = try await source.fetchBalance()
        XCTAssertEqual(balance, 8512)

        let first = try await source.fetchHistory(last: nil, limit: 50)
        let second = try await source.fetchHistory(last: first.last?.id, limit: 50)
        let exhausted = try await source.fetchHistory(last: second.last?.id, limit: 50)
        let all = first + second

        XCTAssertEqual(first.count, 50)
        XCTAssertEqual(second.count, 5)
        XCTAssertTrue(exhausted.isEmpty)
        XCTAssertEqual(all.count, 55)
        XCTAssertEqual(
            all.first?.id.uuidString,
            "00000000-0000-0000-0000-000000000001"
        )
        XCTAssertEqual(first.last?.reason, CreditsHistoryKind.dailyCheckIn.rawValue)
        XCTAssertEqual(second.first?.reason, CreditsHistoryKind.friendJoined.rawValue)
        XCTAssertEqual(
            calendar.component(.day, from: try XCTUnwrap(first.last?.createdAt)),
            5
        )
        XCTAssertEqual(
            calendar.component(.day, from: try XCTUnwrap(second.first?.createdAt)),
            5
        )
        XCTAssertEqual(
            calendar.dateComponents(
                [.year, .month, .day, .hour],
                from: source.referenceDate
            ),
            DateComponents(year: 2026, month: 6, day: 30, hour: 12)
        )

        XCTAssertEqual(all.first?.balanceAfter, 8512)
        for index in 1..<all.count {
            XCTAssertEqual(
                all[index].balanceAfter,
                all[index - 1].balanceAfter - all[index - 1].delta
            )
        }

        for (index, record) in all.enumerated() {
            let expectedID = UUID(uuidString: String(
                format: "00000000-0000-0000-0000-%012X",
                index + 1
            ))
            XCTAssertEqual(record.id, expectedID)
            XCTAssertEqual(
                calendar.component(.year, from: record.createdAt),
                2026
            )
            XCTAssertEqual(
                calendar.component(.month, from: record.createdAt),
                6
            )

            if index == 0 {
                XCTAssertEqual(record.delta, 10)
                XCTAssertEqual(
                    record.reason,
                    CreditsHistoryKind.dailyCheckIn.rawValue
                )
                XCTAssertEqual(calendar.component(.day, from: record.createdAt), 30)
                XCTAssertEqual(calendar.component(.hour, from: record.createdAt), 12)
            } else {
                let pairIndex = index - 1
                let expectedDay = 29 - pairIndex / 2
                let isDaily = pairIndex.isMultiple(of: 2)
                XCTAssertEqual(record.delta, isDaily ? 10 : 100)
                XCTAssertEqual(
                    record.reason,
                    isDaily
                        ? CreditsHistoryKind.dailyCheckIn.rawValue
                        : CreditsHistoryKind.friendJoined.rawValue
                )
                XCTAssertEqual(
                    calendar.component(.day, from: record.createdAt),
                    expectedDay
                )
                XCTAssertEqual(
                    calendar.component(.hour, from: record.createdAt),
                    isDaily ? 12 : 11
                )
            }
        }
    }

    func testKnownReasonsMapWithoutInventingUnknownReason() {
        XCTAssertEqual(
            CreditsHistoryKind(rawValue: "Daily check-in"),
            .dailyCheckIn
        )
        XCTAssertEqual(
            CreditsHistoryKind(rawValue: "Friend joined with your code"),
            .friendJoined
        )
        XCTAssertNil(CreditsHistoryKind(rawValue: "signup"))
    }
}
