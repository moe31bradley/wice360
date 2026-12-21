import Foundation

@main
struct ReplayTests {
    static func main() throws {
        let decoder = JSONDecoder()
        let game = try decoder.decode(Game.self, from: fixture("sportapi-score"))
        let enrichment = try decoder.decode(Enrichment.self, from: fixture("demo-enrichment"))
        let replay = Replay(game: game, enrichment: enrichment, source: .offline)
        let periodOnly = Replay(game: game, enrichment: nil, source: .offline)

        precondition(game.isReplayable)
        precondition(replay.usesOfficialGoalTimes)
        precondition(replay.events.filter { $0.kind == .goal }.count == 8)
        precondition(replay.events.filter { $0.kind == .penalty }.count == 8)
        precondition(replay.events.first { $0.kind == .goal }?.player == "Taya MacDonald")
        precondition(replay.events.first { $0.kind == .goal }?.assists == ["Sofia Ismael", "Abby Stonehouse"])
        precondition(replay.visibleEvents(at: 6.999).isEmpty)
        let firstPenalty = replay.visibleEvents(at: 7)
        precondition(firstPenalty.count == 1 && firstPenalty[0].player == "Rosie Klein")
        precondition(Replay.remainingClock(at: firstPenalty[0].seconds) == "19:53")
        precondition(Replay.period(at: 1080) == 1 && Replay.remainingClock(at: 1080) == "02:00")
        precondition(replay.visibleEvents(at: 1080).map(\.player) ==
                     ["Taya MacDonald", "Angelina DiGirolamo", "Rosie Klein"])
        precondition(Replay.period(at: 1200) == 2 && Replay.remainingClock(at: 1200) == "20:00")
        precondition(replay.score(.away, at: 810.999) == 0)
        precondition(replay.score(.away, at: 811) == 1)
        precondition(replay.score(.home, at: 1375) == 1)
        precondition(replay.score(.away, at: 3548.7) == 4)
        precondition(replay.score(.away, at: 3548.8) == 5)
        precondition(replay.score(.home, at: 3600) == 3)
        precondition(!periodOnly.usesOfficialGoalTimes)
        precondition(periodOnly.score(.away, at: 1199) == 0)
        precondition(periodOnly.score(.away, at: 1200) == 1)
        precondition(periodOnly.score(.away, at: 3600) == 5)
        precondition(enrichment.rosters["home"]?.count == 22)
        precondition(enrichment.rosters["away"]?.count == 22)
        precondition(enrichment.stats["home"]?.shots == 25)
        precondition(enrichment.stats["away"]?.goalies.first?.saves == 22)
        print("Replay tests passed (official event times, period-only fallback, rosters and stats).")
    }

    static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: "Data/\(name).json"))
    }
}
