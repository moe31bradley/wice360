import Foundation

@main
struct SportAPITests {
    static func main() async throws {
        let bundle = Bundle(url: URL(fileURLWithPath: "Data", isDirectory: true))!
        let suite = "SportAPITests.\(UUID())"
        let store = UserDefaults(suiteName: suite)!
        defer { store.removePersistentDomain(forName: suite) }

        unsetenv("SPORTAPI_AI_KEY")
        let offline = SportAPI(session: session(OfflineProtocol.self), store: store, bundle: bundle)
        let noKey = try await offline.fetch(.saturday)
        precondition(noKey.source == .offline && noKey.sportAPIGames.count == 23)
        let sdhlIDs = noKey.games.filter { $0.league.slug == .sdhl }.map(\.id)
        precondition(sdhlIDs.count == 5)

        setenv("SPORTAPI_AI_KEY", "test-key", 1)
        let initial = try offline.savedScores(.saturday)
        precondition(initial.source == .offline && initial.sportAPIGames.count == 23)
        do {
            _ = try await offline.fetch(.saturday)
            preconditionFailure("Expected an offline network error")
        } catch let error as URLError {
            precondition(error.code == .notConnectedToInternet)
        }
        let fallback = try offline.savedScores(.saturday)
        precondition(fallback.source == .offline && fallback.games.map(\.id) == initial.games.map(\.id))

        let online = SportAPI(session: session(SaturdayProtocol.self), store: store, bundle: bundle)
        let fetched = try await online.fetch(.saturday)
        precondition(fetched.source == .api && fetched.sportAPIGames.count == 23)
        precondition(fetched.games.filter { $0.league.slug == .sdhl }.map(\.id) == sdhlIDs)
        let cached = try offline.savedScores(.saturday)
        precondition(cached.source == .cache && cached.games.map(\.id) == fetched.games.map(\.id))

        let slow = SportAPI(session: session(TimeoutProtocol.self), store: store, bundle: bundle)
        do {
            _ = try await slow.fetch(.saturday)
            preconditionFailure("Expected a timeout")
        } catch let error as URLError {
            precondition(error.code == .timedOut)
        }
        let retained = try offline.savedScores(.saturday)
        precondition(retained.source == .cache && retained.games.map(\.id) == fetched.games.map(\.id))

        do {
            _ = try await online.fetch(.replay)
            preconditionFailure("Expected rejection of the Saturday response for replay day")
        } catch SportAPI.LoadError.noGame {}
        let replay = try offline.savedScores(.replay)
        precondition(replay.source == .offline && replay.games.count == 1 && replay.games[0].isReplayable)
        print("SportAPI tests passed (no key, offline fallback, cached data after timeout, wrong-date rejection).")
    }

    private static func session(_ handler: URLProtocol.Type) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [handler]
        return URLSession(configuration: configuration)
    }
}

private class TestProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "sportapi.ai"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
}

private final class OfflineProtocol: TestProtocol {
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
}

private final class TimeoutProtocol: TestProtocol {
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }
}

private final class SaturdayProtocol: TestProtocol {
    override func startLoading() {
        let data = try! Data(contentsOf: URL(fileURLWithPath: "Data/sportapi-dec5.json"))
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
