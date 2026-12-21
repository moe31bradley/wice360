import SwiftUI

private let ink = Color(red: 0.045, green: 0.06, blue: 0.085)
private let panel = Color(red: 0.09, green: 0.12, blue: 0.16)
private let accent = Color(red: 0.43, green: 0.91, blue: 0.90)

@main
struct WiceApp: App {
    var body: some Scene {
        WindowGroup { ScoresView().preferredColorScheme(.dark).tint(accent) }
    }
}

private struct ScoresView: View {
    @State private var replay: Replay?
    @State private var error: String?
    @State private var loading = true
    private let api = SportAPI()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("wice").foregroundStyle(.white)
                        Text("360").foregroundStyle(accent)
                    }
                    .font(.system(.largeTitle, design: .rounded, weight: .black))
                    Text("WOMEN’S HOCKEY  /  SCORE CENTRE")
                        .font(.caption.weight(.bold)).tracking(2).foregroundStyle(accent)
                    Text("Scores").font(.system(.largeTitle, weight: .black)).accessibilityAddTraits(.isHeader)
                    HStack {
                        Label("WED, DEC 9, 2026", systemImage: "calendar")
                        Spacer()
                        Text("NCAA DI")
                    }
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    if let replay {
                        NavigationLink {
                            GameView(replay: replay)
                        } label: {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    ReplayBadge()
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                                }
                                teamRow(.away)
                                teamRow(.home)
                                Divider()
                                HStack {
                                    Text("Replay this game")
                                    Spacer()
                                    Text("6:00 PM ET").foregroundStyle(.secondary)
                                }
                                .font(.footnote.weight(.semibold))
                            }
                            .padding(18)
                            .background(panel, in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                        Text("Scores: \(replay.source.rawValue)").font(.caption).foregroundStyle(.secondary)
                    } else if loading {
                        ProgressView("Loading scores")
                    } else if let error {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Score unavailable").font(.headline)
                            Text(error).font(.subheadline).foregroundStyle(.secondary)
                            Button("Try again") { Task { await load(refresh: true) } }
                                .buttonStyle(.borderedProminent)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(panel, in: RoundedRectangle(cornerRadius: 20))
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 24)
            }
            .background(ink.ignoresSafeArea())
            .refreshable { if api.key != nil { await load(refresh: true) } }
            .toolbar(.hidden, for: .navigationBar)
            .task { if replay == nil { await load() } }
        }
    }

    private func teamRow(_ side: Side) -> some View {
        HStack(spacing: 12) {
            TeamMark(side: side)
            Text(side.name).font(.headline)
            Spacer()
            Text(side.mascot).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func load(refresh: Bool = false) async {
        loading = true
        defer { loading = false }
        do {
            replay = try await api.load(refresh: refresh)
        } catch {
            self.error = error.localizedDescription
            if refresh { replay = nil }
        }
    }
}

private struct TeamMark: View {
    let side: Side

    var body: some View {
        Text(side.abbreviation)
            .font(.system(.caption2, design: .monospaced, weight: .black))
            .foregroundStyle(side == .home ? .black : .white)
            .frame(width: 44, height: 38)
            .background(side == .home ? Color(red: 1, green: 0.56, blue: 0.27) : Color(red: 0.19, green: 0.33, blue: 0.56),
                        in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

private struct ReplayBadge: View {
    var body: some View {
        Label("REPLAY", systemImage: "dot.radiowaves.left.and.right")
            .font(.caption2.weight(.black)).tracking(1)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(accent)
            .background(accent.opacity(0.12), in: Capsule())
    }
}

private struct GameView: View {
    private enum Tab: String, CaseIterable {
        case feed = "Timeline", box = "Box score", rosters = "Rosters"
    }

    let replay: Replay
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = Tab.feed
    @State private var seconds = 0.0
    @State private var speed = 60
    @State private var playing = false

    private var finished: Bool { seconds >= Double(Game.duration) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                scoreboard
                controls
                Picker("Game details", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch tab {
                case .feed: timeline
                case .box: boxScore
                case .rosters: rosters
                }
                sources
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(ink.ignoresSafeArea())
        .navigationTitle("Game centre").navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playing = false }
        }
        .task(id: playing && scenePhase == .active) {
            guard playing, scenePhase == .active else { return }
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled && !finished {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                guard !Task.isCancelled, playing, scenePhase == .active else { return }
                let now = clock.now
                let elapsed = previous.duration(to: now).components
                seconds = min(Double(Game.duration), seconds + Double(speed) *
                    (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18))
                previous = now
            }
            if finished { playing = false }
        }
    }

    private var scoreboard: some View {
        VStack(spacing: 12) {
            ReplayBadge()
            HStack {
                score(.away)
                VStack(spacing: 6) {
                    Text(finished ? "FINAL" : "PERIOD \(Replay.period(at: seconds))")
                        .font(.caption.weight(.black)).tracking(1).foregroundStyle(accent)
                    if !finished {
                        Text("\(Replay.remainingClock(at: seconds)) left")
                            .font(.title3.monospacedDigit().bold())
                    }
                }
                score(.home)
            }
            if let venue = replay.game.venue {
                Text(venue).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(panel, in: RoundedRectangle(cornerRadius: 20))
    }

    private func score(_ side: Side) -> some View {
        VStack(spacing: 4) {
            TeamMark(side: side)
            Text(replay.score(side, at: seconds), format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .black)).monospacedDigit()
            Text(side.name).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    if finished { seconds = 0 }
                    playing.toggle()
                } label: {
                    Label(finished ? "Replay" : playing ? "Pause" : "Play",
                          systemImage: finished ? "arrow.counterclockwise" : playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(ink)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    playing = false
                    seconds = 0
                } label: {
                    Image(systemName: "backward.end.fill").padding(5)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Restart")
                Spacer()
                Picker("Replay speed", selection: $speed) {
                    ForEach([1, 10, 60, 120], id: \.self) { Text("\($0)×").tag($0) }
                }
                .pickerStyle(.menu)
            }
            Slider(value: $seconds, in: 0...Double(Game.duration), onEditingChanged: { editing in
                if editing { playing = false }
            })
            .accessibilityLabel("Replay position")
        }
    }

    private var timeline: some View {
        let visibleEvents = replay.visibleEvents(at: seconds)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Game timeline").font(.headline)
            if !replay.usesOfficialGoalTimes {
                Text("Only period scores are available. The score updates at each period break.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else if visibleEvents.isEmpty {
                Text("Play the replay to see goals and penalties as they happened.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(visibleEvents) { event in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: event.kind == .goal ? "hockey.puck.fill" : "exclamationmark.circle")
                        .foregroundStyle(event.kind == .goal ? accent : .orange)
                        .frame(width: 25)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(event.kind == .goal ? "GOAL" : "PENALTY")  /  \(event.side.abbreviation)")
                            .font(.caption2.weight(.black)).tracking(0.8)
                        Text(event.player).font(.subheadline.weight(.bold))
                        Text(event.detail).font(.caption).foregroundStyle(.secondary)
                        if !event.assists.isEmpty {
                            Text("Assists: \(event.assists.joined(separator: ", "))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Text("P\(event.period) · \(Replay.remainingClock(at: event.seconds)) left")
                        .font(.caption2.monospacedDigit().weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(panel, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var boxScore: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Final box score").font(.headline)
            Text("Full-game totals · contains spoilers").font(.caption).foregroundStyle(.secondary)
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    Text("Team").gridColumnAlignment(.leading)
                    Text("P1")
                    Text("P2")
                    Text("P3")
                    Text("Final")
                    Text("SOG")
                }
                .foregroundStyle(.secondary)
                ForEach(Side.allCases, id: \.self) { side in
                    GridRow {
                        Text(side.abbreviation)
                        ForEach(replay.game[side].periods?.indices ?? 0..<0, id: \.self) { index in
                            Text("\(replay.game[side].periods?[index] ?? 0)")
                        }
                        Text("\(replay.game[side].score ?? 0)").bold().foregroundStyle(accent)
                        Text(replay.enrichment?.stats[side.rawValue].map { "\($0.shots)" } ?? "—")
                    }
                }
            }
            .font(.footnote.monospacedDigit())
            if let enrichment = replay.enrichment {
                Divider()
                Text("Goaltending").font(.headline)
                ForEach(Side.allCases, id: \.self) { side in
                    ForEach(enrichment.stats[side.rawValue]?.goalies ?? []) { goalie in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(goalie.name) · \(side.abbreviation)").font(.subheadline.bold())
                            Text("\(goalie.saves) saves  ·  \(goalie.goalsAgainst) GA  ·  \(goalie.minutes) TOI")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private var rosters: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let enrichment = replay.enrichment {
                ForEach(Side.allCases, id: \.self) { side in
                    Text(side.name).font(.headline)
                    ForEach(enrichment.rosters[side.rawValue] ?? []) { player in
                        NavigationLink {
                            PlayerView(side: side, player: player)
                        } label: {
                            HStack(spacing: 12) {
                                Text("#\(player.number)").font(.caption.monospacedDigit().bold())
                                    .foregroundStyle(accent).frame(width: 38)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(player.name).font(.subheadline.bold())
                                    Text("\(player.position) · \(player.year)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .padding(12).background(panel, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text("Rosters unavailable.").foregroundStyle(.secondary)
            }
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Scores: \(replay.source.rawValue)").foregroundStyle(.secondary)
            if let enrichment = replay.enrichment {
                Link("Demo-only game details: Princeton Athletics", destination: enrichment.boxScoreURL)
                if tab == .rosters {
                    ForEach(Side.allCases, id: \.self) { side in
                        if let url = enrichment.rosterURLs[side.rawValue] {
                            Link("\(side.name) Athletics roster", destination: url)
                        }
                    }
                }
            }
        }
        .font(.caption)
    }
}

private struct PlayerView: View {
    let side: Side
    let player: Enrichment.Player

    var body: some View {
        List {
            Section(side.name) {
                LabeledContent("Number", value: player.number)
                LabeledContent("Position", value: player.position)
                LabeledContent("Class", value: player.year)
                LabeledContent("Hometown", value: player.hometown)
            }
            Section {
                Text("Demo-only data from the school’s public athletics roster.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(ink.ignoresSafeArea())
        .navigationTitle(player.name)
    }
}
