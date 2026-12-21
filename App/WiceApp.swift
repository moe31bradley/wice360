import SwiftUI

@main
struct WiceApp: App {
    var body: some Scene {
        WindowGroup { ScoresView().preferredColorScheme(.dark) }
    }
}

struct GameView: View {
    private enum Tab: String, CaseIterable {
        case feed = "Timeline", box = "Box score", rosters = "Rosters"
    }

    let replay: Replay
    let teams: [Int: TeamBrand]
    let day: ScoreDay
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage private var savedSeconds: Double
    @State private var tab = Tab.feed
    @State private var seconds = 0.0
    @State private var speed = 60
    @State private var playing = false
    @GestureState private var scrubAnchor: Double?
    @State private var revealedFinalBoxScore = false
    @State private var rosterSide = Side.away

    init(replay: Replay, teams: [Int: TeamBrand], day: ScoreDay) {
        self.replay = replay
        self.teams = teams
        self.day = day
        _savedSeconds = AppStorage(wrappedValue: 0, "replay-position-\(replay.game.id)")
    }

    private var finished: Bool { seconds >= Double(Game.duration) }
    private var league: League { replay.game.league.slug }

    var body: some View {
        VStack(spacing: 0) {
            GameTopLine(league: league)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    GameHero(game: replay.game, teams: teams, day: day,
                             status: finished ? "Final" : "Replay",
                             clock: finished ? nil : Replay.periodClock(at: seconds)) {
                        replay.score($0, at: seconds)
                    }
                    Section {
                        VStack(alignment: .leading, spacing: 16) {
                            switch tab {
                            case .feed: timeline
                            case .box: boxScore
                            case .rosters: rosters
                            }
                            sources
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    } header: {
                        VStack(spacing: 12) {
                            controls
                            tabs
                        }
                        .padding(16)
                        .background(ink)
                    }
                }
            }
            .clipped()
        }
        .foregroundStyle(.white)
        .tint(league.lightColor)
        .background(ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { seconds = savedSeconds }
        .onDisappear { pauseAndSave() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { pauseAndSave() }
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
            if finished { pauseAndSave() }
        }
    }

    private func pauseAndSave() {
        playing = false
        savedSeconds = seconds
    }

    private func team(_ side: Side) -> TeamDisplay {
        TeamDisplay(team: replay.game[side], brand: teams[replay.game[side].id])
    }

    private var tabs: some View {
        HStack(spacing: 1) {
            ForEach(Tab.allCases, id: \.self) { option in
                Button {
                    tab = option
                } label: {
                    Text(option.rawValue.uppercased()).font(.headline(16))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(tab == option ? ink : .white)
                        .background(tab == option ? league.lightColor : panel)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == option ? .isSelected : [])
            }
        }
        .background(.white.opacity(0.2))
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(team(.away).code) \(replay.score(.away, at: seconds)) – \(replay.score(.home, at: seconds)) \(team(.home).code)")
                Spacer(minLength: 8)
                Text(finished ? "Final" : Replay.periodClock(at: seconds))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .font(.subheadline.weight(.bold).monospacedDigit())
            .accessibilityElement(children: .combine)
            HStack {
                Button {
                    if finished { rewind() }
                    if playing { pauseAndSave() } else { playing = true }
                } label: {
                    Label(finished ? "Replay" : playing ? "Pause" : "Play",
                          systemImage: finished ? "arrow.counterclockwise" : playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(liveRed)
                }
                .buttonStyle(.plain)
                Button {
                    rewind()
                } label: {
                    Image(systemName: "backward.end.fill").frame(width: 44, height: 44).background(panel)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Restart")
                Spacer()
                Picker("Replay speed", selection: $speed) {
                    ForEach([1, 10, 60, 120], id: \.self) { Text("\($0)×").tag($0) }
                }
                .pickerStyle(.menu)
            }
            replaySlider
        }
    }

    private var replaySlider: some View {
        let duration = Double(Game.duration)
        let position = Binding(get: { seconds }, set: { position in
            playing = false
            seconds = position
            savedSeconds = position
        })
        let slider = Slider(value: position, in: 0...duration)
            .accessibilityLabel("Replay position")
        return slider
            .overlay {
                GeometryReader { geometry in
                    let thumbInset = 16.0
                    let trackWidth = max(1, geometry.size.width - 2 * thumbInset)
                    let startPosition = { (x: CGFloat) -> Double in
                        let offset = x - thumbInset
                        let thumbOffset = trackWidth * seconds / duration
                        let isThumbGrab = offset > 0 && offset < trackWidth && abs(offset - thumbOffset) <= thumbInset
                        return isThumbGrab ? seconds : duration * offset / trackWidth
                    }
                    Color.clear
                        .contentShape(Rectangle())
                        .accessibilityHidden(true)
                        .gesture(DragGesture(minimumDistance: 0)
                            .updating($scrubAnchor) { drag, anchor, _ in
                                if anchor == nil { anchor = startPosition(drag.startLocation.x) }
                            }
                            .onChanged { drag in
                                playing = false
                                let anchor = scrubAnchor ?? startPosition(drag.startLocation.x)
                                let offset = duration * drag.translation.width / trackWidth
                                seconds = max(0, min(duration, anchor + offset))
                            }
                            .onEnded { _ in savedSeconds = seconds })
                }
            }
    }

    private func rewind() {
        seconds = 0
        revealedFinalBoxScore = false
        pauseAndSave()
    }

    private var timeline: some View {
        let visibleEvents = replay.visibleEvents(at: seconds)
        return VStack(alignment: .leading, spacing: 10) {
            Text("GAME TIMELINE").font(.headline(23)).accessibilityAddTraits(.isHeader)
            if !replay.usesOfficialGoalTimes {
                Text("Scoring updates at the end of each period.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            } else if visibleEvents.isEmpty {
                Text("No goals or penalties yet.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(visibleEvents) { event in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: event.kind == .goal ? "hockey.puck.fill" : "exclamationmark.circle")
                        .foregroundStyle(event.kind == .goal ? league.lightColor : .orange)
                        .frame(width: 25)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(event.kind == .goal ? "GOAL" : "PENALTY")  /  \(team(event.side).code)")
                            .font(.caption2.weight(.black)).tracking(0.8)
                        Text(event.player).font(.subheadline.weight(.bold))
                        Text(event.detail).font(.caption).foregroundStyle(.white.opacity(0.75))
                        if !event.assists.isEmpty {
                            Text("Assists: \(event.assists.joined(separator: ", "))")
                                .font(.caption).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    Spacer(minLength: 4)
                    Text(Replay.periodClock(at: event.seconds))
                        .font(.caption2.monospacedDigit().weight(.bold)).foregroundStyle(.white.opacity(0.75))
                }
                .padding(12)
                .background(panel)
                .overlay(alignment: .leading) {
                    Rectangle().fill(event.kind == .goal ? league.lightColor : .orange).frame(width: 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var boxScore: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("FINAL BOX SCORE").font(.headline(23)).accessibilityAddTraits(.isHeader)
            if Replay.showsFinalBoxScore(at: seconds, revealed: revealedFinalBoxScore) {
                Text("Full-game totals").font(.caption).foregroundStyle(.white.opacity(0.75))
                PeriodTable(game: replay.game, teams: teams, includeShots: replay.enrichment != nil) { side in
                    replay.enrichment?.stats[side.rawValue]?.shots
                }
                if let enrichment = replay.enrichment {
                    Divider()
                    Text("Goaltending").font(.headline)
                    ForEach(Side.allCases, id: \.self) { side in
                        ForEach(enrichment.stats[side.rawValue]?.goalies ?? []) { goalie in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(goalie.name) · \(team(side).code)").font(.subheadline.bold())
                                Text("\(goalie.saves) saves  ·  \(goalie.goalsAgainst) GA  ·  \(goalie.minutes) TOI")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                            }
                        }
                    }
                }
            } else {
                Text("Full-game totals contain spoilers.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                Button("Reveal final box score") { revealedFinalBoxScore = true }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(panel)
    }

    private var rosters: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let enrichment = replay.enrichment {
                Picker("Roster team", selection: $rosterSide) {
                    ForEach(Side.allCases, id: \.self) { side in
                        Text(team(side).name).tag(side)
                    }
                }
                .pickerStyle(.segmented)
                if let players = enrichment.rosters[rosterSide.rawValue], !players.isEmpty {
                    let teamName = team(rosterSide).name
                    ForEach(players) { player in
                        NavigationLink {
                            PlayerView(team: teamName, player: player)
                        } label: {
                            HStack(spacing: 12) {
                                Text("#\(player.number)").font(.caption.monospacedDigit().bold())
                                    .foregroundStyle(league.lightColor).frame(width: 38)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(player.name).font(.subheadline.bold())
                                    Text("\(player.position) · \(player.year)")
                                        .font(.caption).foregroundStyle(.white.opacity(0.75))
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .padding(12).background(panel)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text("Roster unavailable for \(team(rosterSide).name).")
                        .foregroundStyle(.white.opacity(0.75))
                }
            } else {
                Text("Rosters unavailable.").foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Scores: \(replay.source.rawValue)").foregroundStyle(.white.opacity(0.75))
            if let enrichment = replay.enrichment {
                Link("Demo-only game details: Princeton Athletics", destination: enrichment.boxScoreURL)
                if tab == .rosters {
                    ForEach(Side.allCases, id: \.self) { side in
                        if let url = enrichment.rosterURLs[side.rawValue] {
                            Link("\(team(side).name) Athletics roster", destination: url)
                        }
                    }
                }
            }
        }
        .font(.caption)
    }
}

private struct PlayerView: View {
    let team: String
    let player: Enrichment.Player

    var body: some View {
        List {
            Section(team) {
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
        .toolbar(.visible, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}
