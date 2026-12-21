import Foundation

enum Side: String, Codable, CaseIterable {
    case away, home
}

enum League: String, Decodable, CaseIterable {
    case pwhl
    case sdhl
    case ncaa = "ncaa-women"

    var shortName: String {
        switch self {
        case .pwhl: "PWHL"
        case .sdhl: "SDHL"
        case .ncaa: "NCAA DI"
        }
    }

    var name: String {
        switch self {
        case .pwhl: "Professional Women’s Hockey League"
        case .sdhl: "Swedish Women’s Hockey League"
        case .ncaa: "NCAA Division I Women’s Hockey"
        }
    }
}

enum ScoreDay: String, CaseIterable {
    case saturday = "2026-12-05"
    case replay = "2026-12-09"

    static let easternTimeZone = TimeZone(identifier: "America/New_York")!

    var storageName: String { self == .saturday ? "sportapi-dec5" : "sportapi-score" }
    var leagues: String { self == .saturday ? "pwhl,ncaa-women" : "ncaa-women" }
    var tabName: String { self == .saturday ? "SAT DEC 5" : "WED DEC 9" }
    var title: String { self == .saturday ? "Saturday scores" : "Wednesday replay" }
    var fullDate: String { self == .saturday ? "Saturday, December 5, 2026" : "Wednesday, December 9, 2026" }
}

struct TeamBrand: Decodable, Identifiable {
    let id: Int
    let name: String
    let shortName: String
    let abbreviation: String
    let league: League
    let conference: String?
    let primaryColor: String
    let secondaryColor: String
    let logoAsset: String
    let logoSource: URL
}

struct ScoreSchedule: Decodable {
    let date: String
    let data: [Game]

    func games(for day: ScoreDay) -> [Game] {
        guard date == day.rawValue else { return [] }
        return data.filter { day == .saturday || $0.isReplayable }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }
}

struct SDHLSnapshot: Decodable {
    let date: String
    let sourceURL: URL
    let data: [Game]

    var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let gameDay = formatter.date(from: date) else { return date }
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter.string(from: gameDay)
    }
}

struct Game: Decodable, Identifiable {
    static let replayID = 8246
    static let periodLength = 1200
    static let duration = 3 * periodLength

    static func tickerGames(_ games: [Game], league: League?) -> [Game] {
        games.filter { league == nil || $0.league.slug == league }
            .sorted { ($0.league.slug == .pwhl ? 0 : 1, $0.start, $0.id)
                < ($1.league.slug == .pwhl ? 0 : 1, $1.start, $1.id) }
    }

    struct Team: Decodable {
        let id: Int
        let name: String
        let slug: String
        let abbreviation: String?
        let score: Int?
        let periods: [Int]?
        let shootout: Int?
        let demoShots: Int?
    }

    struct Competition: Decodable {
        let slug: League
    }

    let id: Int
    let league: Competition
    let venue: String?
    let start: String
    let status: String
    let home: Team
    let away: Team
    let demoBoxScoreURL: URL?

    subscript(side: Side) -> Team { side == .home ? home : away }

    var easternStartTime: String? {
        guard let date = (try? Date.ISO8601FormatStyle().parse(start))
            ?? (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(start)) else { return nil }
        return Self.easternClock.string(from: date)
    }

    private static let easternClock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = ScoreDay.easternTimeZone
        formatter.dateFormat = "h:mm a 'ET'"
        return formatter
    }()

    func hasLowerScore(_ side: Side) -> Bool {
        let other = side == .home ? Side.away : .home
        guard let score = self[side].score, let otherScore = self[other].score else { return false }
        return score < otherScore
    }

    var statusLabel: String {
        switch status {
        case "FT": "Final"
        case "AOT": "Final / OT"
        case "AP": "Final / SO"
        case "NS": "Scheduled"
        case "POST": "Postponed"
        case "CANC": "Cancelled"
        case "SUSP": "Suspended"
        case "ABD": "Abandoned"
        case "P1", "P2", "P3", "OT", "PT", "BT": "Live"
        default: status
        }
    }

    var periodLabels: [String] {
        let count = max(home.periods?.count ?? 0, away.periods?.count ?? 0)
        return (0..<count).map { $0 < 3 ? "P\($0 + 1)" : $0 == 3 ? "OT" : "OT\($0 - 2)" }
    }

    var isReplayable: Bool {
        id == Self.replayID && league.slug == .ncaa && status == "FT"
            && start.hasPrefix(ScoreDay.replay.rawValue)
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

    static func showsFinalBoxScore(at seconds: Double, revealed: Bool) -> Bool {
        revealed || seconds >= Double(Game.duration)
    }

    static func period(at seconds: Double) -> Int {
        Int(seconds) / Game.periodLength + 1
    }

    static func remainingClock(at seconds: Double) -> String {
        let remaining = Game.periodLength - Int(seconds) % Game.periodLength
        return String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }

    static func periodClock(at seconds: Double) -> String {
        "P\(period(at: seconds)) · \(remainingClock(at: seconds))"
    }
}
