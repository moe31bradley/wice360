import Foundation
import OSLog

struct SportAPI {
    private struct Response: Decodable {
        let data: [Game]
    }

    enum LoadError: LocalizedError {
        case noGame, badStatus(Int), noScore

        var errorDescription: String? {
            switch self {
            case .noGame: "SportAPI.ai did not return this finished game with period scores."
            case .badStatus(let code): "SportAPI.ai returned HTTP \(code). Check your demo key and try again."
            case .noScore: "The bundled score snapshot could not be loaded."
            }
        }
    }

    private static let log = Logger(subsystem: "com.wice360.replay", category: "SportAPI")
    private static let cacheKey = "sportapi-score-8246-v1"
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

    func load(refresh: Bool = false) async throws -> Replay {
        let enrichment: Enrichment? = decodeResource("demo-enrichment")
        guard let key else {
            guard let game: Game = decodeResource("sportapi-score"), game.isReplayable else {
                throw LoadError.noScore
            }
            return Replay(game: game, enrichment: enrichment, source: .offline)
        }
        if !refresh, let data = store.data(forKey: Self.cacheKey), let game = try? findGame(in: data) {
            return Replay(game: game, enrichment: enrichment, source: .cache)
        }
        let url = URL(string: "https://sportapi.ai/api/hockey/games/date/\(Game.date)?league=ncaa-women")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(key, forHTTPHeaderField: "X-Api-Key")
        Self.log.info("GET \(url.path, privacy: .public)")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Self.log.info("HTTP \(status, privacy: .public) \(url.path, privacy: .public)")
        guard status == 200 else { throw LoadError.badStatus(status) }
        let game = try findGame(in: data)
        Self.log.info("Loaded completed game \(game.id, privacy: .public) from SportAPI.ai")
        store.set(data, forKey: Self.cacheKey)
        return Replay(game: game, enrichment: enrichment, source: .api)
    }

    private func findGame(in data: Data) throws -> Game {
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let game = response.data.first(where: \.isReplayable) else { throw LoadError.noGame }
        return game
    }

    private func decodeResource<T: Decodable>(_ file: String) -> T? {
        guard let url = bundle.url(forResource: file, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
