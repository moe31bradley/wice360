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
    @Environment(\.dynamicTypeSize) private var typeSize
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
                LazyVStack(alignment: .leading, spacing: 0,
                           pinnedViews: typeSize.isAccessibilitySize ? [] : [.sectionHeaders]) {
                    GameHero(game: replay.game, teams: teams, day: day,
                             status: finished ? "Final" : "Replay",
                             clock: finished ? nil : Replay.periodClock(at: seconds),
                             spokenClock: Replay.spokenPosition(at: seconds)) {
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
                let oldSeconds = seconds
                seconds = min(Double(Game.duration), seconds + Double(speed) *
                    (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18))
                if UIAccessibility.isVoiceOverRunning {
                    let before = replay.playbackScore(at: oldSeconds)
                    let after = replay.playbackScore(at: seconds)
                    if let message = after.announcement(after: before, away: team(.away).spokenName,
                                                       home: team(.home).spokenName) {
                        var announcement = AttributedString(message)
                        announcement.accessibilitySpeechAnnouncementPriority = .low
                        AccessibilityNotification.Announcement(announcement).post()
                    }
                }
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
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 1))
            : AnyLayout(HStackLayout(spacing: 1))
        return layout {
            ForEach(Tab.allCases, id: \.self) { option in
                Button {
                    tab = option
                } label: {
                    Text(option.rawValue.uppercased()).displayFont(16, relativeTo: .subheadline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4).padding(.vertical, 5)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(tab == option ? ink : .white)
                        .background(tab == option ? league.lightColor : panel)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == option ? .isSelected : [])
            }
        }
        .background(.white.opacity(0.2))
    }

    private var controls: some View {
        VStack(spacing: 8) {
            scoreLine
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout())
            layout {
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
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        rewind()
                    } label: {
                        Image(systemName: "backward.end.fill").frame(width: 44, height: 44).background(panel)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Restart")
                }
                if !typeSize.isAccessibilitySize { Spacer() }
                Picker(selection: $speed) {
                    ForEach([1, 10, 60, 120], id: \.self) { rate in
                        Text("\(rate)×").accessibilityLabel("\(rate) times speed").tag(rate)
                    }
                } label: {
                    Text("Replay speed")
                }
                .pickerStyle(.menu)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            replaySlider
        }
    }

    private var replaySlider: some View {
        let duration = Double(Game.duration)
        let position = Binding(get: { seconds }, set: seek)
        let slider = Slider(value: position, in: 0...duration)
            .accessibilityLabel("Replay position, \(Replay.spokenPosition(at: seconds))")
            .accessibilityHint("Adjusts by one game minute and pauses playback")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: seek(Replay.positionByMinute(from: seconds, forward: true))
                case .decrement: seek(Replay.positionByMinute(from: seconds, forward: false))
                @unknown default: break
                }
            }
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

    private var scoreLine: some View {
        let away = replay.score(.away, at: seconds)
        let home = replay.score(.home, at: seconds)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout())
        return layout {
            Text("\(team(.away).code) \(away) – \(home) \(team(.home).code)")
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            Text(finished ? "Final" : Replay.periodClock(at: seconds))
                .foregroundStyle(.white.opacity(0.75))
        }
        .font(.subheadline.weight(.bold).monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(team(.away).spokenName) \(away), \(team(.home).spokenName) \(home), \(finished ? "Final" : Replay.spokenPosition(at: seconds))")
    }

    private func seek(_ position: Double) {
        seconds = position
        pauseAndSave()
    }

    private func rewind() {
        seconds = 0
        revealedFinalBoxScore = false
        pauseAndSave()
    }

    private var timeline: some View {
        let visibleEvents = replay.visibleEvents(at: seconds)
        return VStack(alignment: .leading, spacing: 10) {
            Text("GAME TIMELINE").displayFont(23, relativeTo: .title3).accessibilityAddTraits(.isHeader)
            if !replay.usesOfficialGoalTimes {
                Text("Scoring updates at the end of each period.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            } else if visibleEvents.isEmpty {
                Text("No goals or penalties yet.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(visibleEvents) { event in
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                layout {
                    Image(systemName: event.kind == .goal ? "hockey.puck.fill" : "exclamationmark.circle")
                        .foregroundStyle(event.kind == .goal ? league.lightColor : .orange)
                        .frame(width: 25)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(event.kind == .goal ? "GOAL" : "PENALTY")  /  \(team(event.side).code)")
                            .font(.caption2.weight(.black)).tracking(0.8)
                            .accessibilityLabel("\(event.kind == .goal ? "Goal" : "Penalty"), \(team(event.side).spokenName)")
                        Text(event.player).font(.subheadline.weight(.bold))
                        Text(event.detail).font(.caption).foregroundStyle(.white.opacity(0.75))
                        if !event.assists.isEmpty {
                            Text("Assists: \(event.assists.joined(separator: ", "))")
                                .font(.caption).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
                    Text(Replay.periodClock(at: event.seconds))
                        .font(.caption2.monospacedDigit().weight(.bold)).foregroundStyle(.white.opacity(0.75))
                        .accessibilityLabel(Replay.spokenPosition(at: event.seconds))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(panel)
                .overlay(alignment: .leading) {
                    Rectangle().fill(event.kind == .goal ? league.lightColor : .orange).frame(width: 2)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var boxScore: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("FINAL BOX SCORE").displayFont(23, relativeTo: .title3).accessibilityAddTraits(.isHeader)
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
                if typeSize.isAccessibilitySize {
                    rosterPicker.pickerStyle(.menu)
                } else {
                    rosterPicker.pickerStyle(.segmented)
                }
                if let players = enrichment.rosters[rosterSide.rawValue], !players.isEmpty {
                    ForEach(players) { player in
                        NavigationLink {
                            PlayerView(team: team(rosterSide), league: league, player: player)
                        } label: {
                            HStack(spacing: 12) {
                                Text("#\(player.number)").font(.caption.monospacedDigit().bold())
                                    .foregroundStyle(league.lightColor).fixedSize()
                                    .accessibilityLabel("Number \(player.number)")
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(player.name).font(.subheadline.bold())
                                    Text("\(player.position) · \(player.year)")
                                        .font(.caption).foregroundStyle(.white.opacity(0.75))
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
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

    private var rosterPicker: some View {
        Picker("Roster team", selection: $rosterSide) {
            ForEach(Side.allCases, id: \.self) { side in
                Text(team(side).name).tag(side)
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
    let team: TeamDisplay
    let league: League
    let player: Enrichment.Player

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GameTopLine(league: league, backTitle: "Rosters")
                HStack(spacing: 12) {
                    TeamMark(team: team, size: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(team.name.uppercased())
                            .font(.system(.caption, design: .monospaced).bold())
                        Text(player.name.uppercased())
                            .displayFont(30, relativeTo: .title).accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .background {
                    LinearGradient(colors: [ink, league.brandColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                    LeaguePattern(league: league)
                }
                .overlay(alignment: .bottom) { Rectangle().fill(league.lightColor).frame(height: 2) }
                VStack(spacing: 0) {
                    detail("Number", player.number)
                    detail("Position", player.position)
                    detail("Class", player.year)
                    detail("Hometown", player.hometown)
                }
                .background(panel)
                Text("Demo-only data from the school’s public athletics roster.")
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                    .padding(16)
            }
        }
        .clipped()
        .foregroundStyle(.white)
        .background(ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        LabeledContent(label) { Text(value).foregroundStyle(.white.opacity(0.75)) }
            .font(.subheadline)
            .padding(12).padding(.horizontal, 4)
            .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
    }
}
