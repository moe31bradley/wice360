import Foundation
import OSLog

struct SportAPI {
    struct Scores {
        let sportAPIGames: [Game]
        let source: ScoreSource
        let teams: [Int: TeamBrand]
        let replayEnrichment: Enrichment?
        let sdhl: SDHLSnapshot?

        var games: [Game] { sportAPIGames + (sdhl?.data ?? []) }
    }

    enum LoadError: LocalizedError {
        case noGame, badStatus(Int), noScore

        var errorDescription: String? {
            switch self {
            case .noGame: "SportAPI.ai returned no scores for this date."
            case .badStatus(let code): "SportAPI.ai returned HTTP \(code). Check your demo key and try again."
            case .noScore: "The bundled score snapshot could not be loaded."
            }
        }
    }

    private static let log = Logger(subsystem: "com.wice360.replay", category: "SportAPI")
    private let session: URLSession
    private let store: UserDefaults
    private let bundle: Bundle

    init(session: URLSession = .shared, store: UserDefaults = .standard, bundle: Bundle = .main) {
        self.session = session
        self.store = store
        self.bundle = bundle
    }

    var key: String? {
        #if DEBUG
        let configured = ProcessInfo.processInfo.environment["SPORTAPI_AI_KEY"]
            ?? bundle.object(forInfoDictionaryKey: "SportAPIKey") as? String
        let value = configured?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty || value.hasPrefix("$(") ? nil : value
        #else
        return nil
        #endif
    }

    func load(_ day: ScoreDay, refresh: Bool = false) async throws -> Scores {
        let catalog: [TeamBrand] = decodeResource("teams") ?? []
        let teams = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        let enrichment: Enrichment? = day == .replay ? decodeResource("demo-enrichment") : nil
        let sdhl: SDHLSnapshot? = day == .saturday ? decodeResource("sdhl-demo") : nil
        let cacheKey = "sportapi-schedule-\(day.rawValue)-v1"
        guard let key else {
            guard let snapshot: ScoreSchedule = decodeResource(day.storageName),
                  !snapshot.games(for: day).isEmpty else {
                throw LoadError.noScore
            }
            return Scores(sportAPIGames: snapshot.games(for: day), source: .offline, teams: teams,
                          replayEnrichment: enrichment, sdhl: sdhl)
        }
        if !refresh, let data = store.data(forKey: cacheKey), let games = try? games(in: data, day: day) {
            return Scores(sportAPIGames: games, source: .cache, teams: teams, replayEnrichment: enrichment, sdhl: sdhl)
        }
        var components = URLComponents(string: "https://sportapi.ai/api/hockey/games/date/\(day.rawValue)")!
        components.queryItems = [.init(name: "league", value: day.leagues),
                                 .init(name: "tz", value: ScoreDay.easternTimeZone.identifier)]
        let url = components.url!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(key, forHTTPHeaderField: "X-Api-Key")
        Self.log.info("GET \(url.path, privacy: .public)")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Self.log.info("HTTP \(status, privacy: .public) \(url.path, privacy: .public)")
        guard status == 200 else { throw LoadError.badStatus(status) }
        let games = try games(in: data, day: day)
        Self.log.info("Loaded \(games.count, privacy: .public) games for \(day.rawValue, privacy: .public)")
        store.set(data, forKey: cacheKey)
        return Scores(sportAPIGames: games, source: .api, teams: teams, replayEnrichment: enrichment, sdhl: sdhl)
    }

    private func games(in data: Data, day: ScoreDay) throws -> [Game] {
        let games = try JSONDecoder().decode(ScoreSchedule.self, from: data).games(for: day)
        guard !games.isEmpty else { throw LoadError.noGame }
        return games
    }

    private func decodeResource<T: Decodable>(_ file: String) -> T? {
        guard let url = bundle.url(forResource: file, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
