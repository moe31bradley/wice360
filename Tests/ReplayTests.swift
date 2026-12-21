import Foundation

@main
struct ReplayTests {
    static func main() throws {
        let decoder = JSONDecoder()
        let replayDay = try decoder.decode(ScoreSchedule.self, from: fixture("sportapi-score"))
        let day = try decoder.decode(ScoreSchedule.self, from: fixture("sportapi-dec5"))
        let sdhl = try decoder.decode(SDHLSnapshot.self, from: fixture("sdhl-demo"))
        let brands = try decoder.decode([TeamBrand].self, from: fixture("teams"))
        let game = replayDay.games(for: .replay)[0]
        let enrichment = try decoder.decode(Enrichment.self, from: fixture("demo-enrichment"))
        let replay = Replay(game: game, enrichment: enrichment, source: .offline)
        let periodOnly = Replay(game: game, enrichment: nil, source: .offline)

        precondition(game.isReplayable)
        let saturday = day.games(for: .saturday)
        precondition(saturday.count == 23 && Set(saturday.map(\.id)).count == 23)
        precondition(saturday.filter { $0.league.slug == .pwhl }.count == 3)
        precondition(saturday.filter { $0.league.slug == .ncaa }.count == 20)
        precondition(day.games(for: .replay).isEmpty)
        precondition(saturday.contains { $0.start.hasPrefix("2026-12-06") })
        precondition(saturday.allSatisfy { $0.easternStartTime != nil })
        precondition(saturday.filter { $0.league.slug == .pwhl }.compactMap(\.easternStartTime)
                     == ["3:00 PM ET", "7:00 PM ET", "7:00 PM ET"])

        let payload = try JSONSerialization.jsonObject(with: fixture("sportapi-dec5")) as? [String: Any]
        var sample = (payload?["data"] as? [[String: Any]])?.first ?? [:]
        sample["start"] = "2026-07-05T23:15:00.000Z"
        let summer = try decoder.decode(Game.self, from: JSONSerialization.data(withJSONObject: sample))
        precondition(summer.easternStartTime == "7:15 PM ET")
        for invalidStart in ["", "not a timestamp"] {
            sample["start"] = invalidStart
            let invalidGame = try decoder.decode(Game.self, from: JSONSerialization.data(withJSONObject: sample))
            precondition(invalidGame.easternStartTime == nil)
        }

        precondition(game.hasLowerScore(.home) && !game.hasLowerScore(.away))
        let tied = saturday.first { $0.id == 8237 }
        precondition(tied?.statusLabel == "Final / OT" && tied?.periodLabels == ["P1", "P2", "P3", "OT"])
        precondition(tied?.home.score == 1 && tied?.away.score == 1)
        precondition(tied?.accessibilityMatchup(away: "Away", home: "Home") == "Away 1 at Home 1, Final after overtime")
        precondition(game.accessibilityMatchup(away: "Penn State", home: "Princeton") == "Penn State at Princeton, replay")
        precondition(Game.spokenPeriod(0) == "Period 1" && Game.spokenPeriod(3) == "Overtime")
        precondition(tied?.hasLowerScore(.home) == false && tied?.hasLowerScore(.away) == false)
        sample["home"] = (sample["home"] as? [String: Any])?.filter { $0.key != "score" }
        let unscored = try decoder.decode(Game.self, from: JSONSerialization.data(withJSONObject: sample))
        precondition(!unscored.hasLowerScore(.away) && !unscored.hasLowerScore(.home))
        let brandIDs = Set(brands.map(\.id))
        precondition(brands.filter { $0.league != .sdhl }.count == 46 && brandIDs.count == brands.count)
        precondition(brands.filter { $0.league == .sdhl }.count == 10)
        precondition((saturday + [game] + sdhl.data).allSatisfy {
            brandIDs.contains($0.away.id) && brandIDs.contains($0.home.id)
        })
        precondition(sdhl.date == "2026-12-06" && sdhl.dateLabel == "Sunday, December 6, 2026")
        precondition(sdhl.sourceURL.host == "stats.swehockey.se")
        precondition(sdhl.data.count == 5 && Set((saturday + sdhl.data).map(\.id)).count == 28)
        let combined = saturday + sdhl.data
        let ticker = Game.tickerGames(combined, league: nil)
        precondition(ticker.count == 28 && ticker.filter { $0.league.slug == .sdhl }.map(\.id) == sdhl.data.map(\.id))
        precondition(Game.tickerGames(combined, league: .sdhl).map(\.id) == sdhl.data.map(\.id))
        precondition(sdhl.data.allSatisfy {
            $0.start.hasPrefix(sdhl.date) && $0.league.slug == .sdhl && !$0.isReplayable &&
            $0.demoBoxScoreURL?.host == sdhl.sourceURL.host &&
            $0.home.demoShots != nil && $0.away.demoShots != nil
        })
        let shootout = sdhl.data.first { $0.id == 1110758 }
        precondition(shootout?.statusLabel == "Final / SO" && shootout?.periodLabels == ["P1", "P2", "P3", "OT"])
        precondition(shootout?.home.score == 2 && shootout?.away.score == 3)
        precondition(shootout?.away.shootout == 1 && shootout?.away.demoShots == 34)
        precondition(sdhl.data.filter { $0.statusLabel == "Final / OT" }.count == 1)
        for team in brands {
            let path = "App/TeamLogos.xcassets/\(team.logoAsset).imageset/Contents.json"
            precondition(FileManager.default.fileExists(atPath: path))
        }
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
        precondition(Replay.periodClock(at: 1080) == "P1 · 02:00")
        precondition(Replay.periodClock(at: firstPenalty[0].seconds) == "P1 · 19:53")
        precondition(replay.visibleEvents(at: 1080).map(\.player) ==
                     ["Taya MacDonald", "Angelina DiGirolamo", "Rosie Klein"])
        precondition(Replay.period(at: 1200) == 2 && Replay.remainingClock(at: 1200) == "20:00")
        precondition(Replay.spokenPosition(at: 1199) == "Period 1, 1 second remaining")
        precondition(Replay.spokenPosition(at: 1200) == "Period 2, 20 minutes remaining")
        precondition(Replay.spokenPosition(at: 3600) == "End of replay")
        precondition(Replay.positionByMinute(from: 1170.5, forward: true) == 1230.5)
        precondition(Replay.positionByMinute(from: 1230.5, forward: false) == 1170.5)
        precondition(Replay.positionByMinute(from: 30, forward: false) == 0)
        precondition(Replay.positionByMinute(from: 3570, forward: true) == Double(Game.duration))
        precondition(replay.score(.away, at: 810.999) == 0)
        precondition(replay.score(.away, at: 811) == 1)
        precondition(replay.score(.home, at: 1375) == 1)
        precondition(replay.score(.away, at: 3548.7) == 4)
        precondition(replay.score(.away, at: 3548.8) == 5)
        precondition(replay.score(.home, at: 3600) == 3)
        precondition(!Replay.showsFinalBoxScore(at: 0, revealed: false))
        precondition(!Replay.showsFinalBoxScore(at: 3599.999, revealed: false))
        precondition(Replay.showsFinalBoxScore(at: 3600, revealed: false))
        precondition(Replay.showsFinalBoxScore(at: 0, revealed: true))
        precondition(!periodOnly.usesOfficialGoalTimes)
        precondition(periodOnly.score(.away, at: 1199) == 0)
        precondition(periodOnly.score(.away, at: 1200) == 1)
        precondition(periodOnly.score(.away, at: 3600) == 5)
        func announcement(_ from: Double, _ to: Double, in replay: Replay) -> String? {
            replay.playbackScore(at: to).announcement(after: replay.playbackScore(at: from),
                                                       away: "Penn State", home: "Princeton")
        }
        precondition(announcement(0, 7, in: replay) == nil)
        precondition(announcement(810.999, 811, in: replay) == "Penn State 1, Princeton 0.")
        precondition(announcement(1199, 1200, in: periodOnly) == "Penn State 1, Princeton 0.")
        precondition(announcement(3599, 3600, in: replay) == "Final. Penn State 5, Princeton 3.")
        precondition(enrichment.rosters["home"]?.count == 22)
        precondition(enrichment.rosters["away"]?.count == 22)
        precondition(enrichment.stats["home"]?.shots == 25)
        precondition(enrichment.stats["away"]?.goalies.first?.saves == 22)
        print("Replay and schedule tests passed (23 SportAPI scores, 5 SDHL scores, 56 team marks, overtime, shootouts, official events and period fallback).")
    }

    static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: "Data/\(name).json"))
    }
}
