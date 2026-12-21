import Foundation

enum Side: String, Codable, CaseIterable {
    case away, home

    var name: String { self == .home ? "Princeton" : "Penn State" }
    var mascot: String { self == .home ? "Tigers" : "Nittany Lions" }
    var abbreviation: String { self == .home ? "PRIN" : "PSU" }
}

struct Game: Decodable {
    static let date = "2026-12-09"
    static let id = 8246
    static let periodLength = 1200
    static let duration = 3 * periodLength

    struct Team: Decodable {
        let slug: String
        let score: Int?
        let periods: [Int]?
    }

    let id: Int
    let venue: String?
    let start: String
    let status: String
    let home: Team
    let away: Team

    subscript(side: Side) -> Team { side == .home ? home : away }

    var isReplayable: Bool {
        id == Self.id && status == "FT"
            && start.hasPrefix(Self.date)
            && home.slug == "princeton-tigers-women" && away.slug == "penn-state-nittany-lions-women"
            && Side.allCases.allSatisfy { side in
                guard let periods = self[side].periods, periods.count == 3,
                      periods.allSatisfy({ $0 >= 0 }) else { return false }
                return periods.reduce(0, +) == self[side].score
            }
    }
}

struct Enrichment: Decodable {
    struct Player: Decodable, Identifiable {
        var id: String { name }
        let number: String
        let name: String
        let position: String
        let year: String
        let hometown: String
    }

    struct Stats: Decodable {
        struct Goalie: Decodable, Identifiable {
            var id: String { name }
            let name: String
            let minutes: String
            let saves: Int
            let goalsAgainst: Int
        }
        let shots: Int
        let shotsByPeriod: [Int]
        let goalies: [Goalie]
    }

    struct Event: Decodable, Identifiable {
        var id: String { "\(seconds)-\(side)-\(kind)-\(player)" }
        enum Kind: String, Decodable { case goal, penalty }
        let side: Side
        let kind: Kind
        let seconds: Double
        let player: String
        let assists: [String]
        let detail: String
        var period: Int { Replay.period(at: seconds) }
    }

    let gameID: Int
    let boxScoreURL: URL
    let rosterURLs: [String: URL]
    let events: [Event]
    let stats: [String: Stats]
    let rosters: [String: [Player]]
}

enum ScoreSource: String {
    case api = "SportAPI.ai"
    case cache = "SportAPI.ai · cached"
    case offline = "Offline SportAPI.ai snapshot"
}

struct Replay {
    let game: Game
    let enrichment: Enrichment?
    let source: ScoreSource

    var usesOfficialGoalTimes: Bool {
        guard let enrichment, enrichment.gameID == game.id else { return false }
        let goals = enrichment.events.filter { $0.kind == .goal }
        guard goals.allSatisfy({ $0.seconds >= 0 && $0.seconds < Double(Game.duration) }) else { return false }
        return Side.allCases.allSatisfy { side in
            let counts = (1...3).map { period in
                goals.filter { $0.side == side && $0.period == period }.count
            }
            return counts == game[side].periods
        }
    }

    var events: [Enrichment.Event] {
        guard let enrichment, enrichment.gameID == game.id else { return [] }
        return enrichment.events.filter { $0.kind != .goal || usesOfficialGoalTimes }
    }

    func visibleEvents(at seconds: Double) -> [Enrichment.Event] {
        events.filter { $0.seconds <= seconds }.reversed()
    }

    func score(_ side: Side, at seconds: Double) -> Int {
        if usesOfficialGoalTimes {
            return events.filter { $0.kind == .goal && $0.side == side && $0.seconds <= seconds }.count
        }
        let completed = max(0, min(3, Int(seconds) / Game.periodLength))
        return game[side].periods?.prefix(completed).reduce(0, +) ?? 0
    }

    static func period(at seconds: Double) -> Int {
        Int(seconds) / Game.periodLength + 1
    }

    static func remainingClock(at seconds: Double) -> String {
        let remaining = Game.periodLength - Int(seconds) % Game.periodLength
        return String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }
}
