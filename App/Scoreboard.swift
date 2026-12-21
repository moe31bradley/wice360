import SwiftUI

let ink = Color(rgb: "101115")
let panel = Color(rgb: "1B1D23")
let rule = Color(rgb: "393C45")
let liveRed = Color(rgb: "C9232C")
private let lightLiveRed = Color(rgb: "FF8189")

extension Color {
    init(rgb: String) {
        let rgb = UInt32(rgb, radix: 16) ?? 0
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

extension Font {
    static func headline(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.condensed)
    }
}

extension League {
    var brandColor: Color {
        switch self {
        case .pwhl: Color(rgb: "33058D")
        case .sdhl: Color(rgb: "795100")
        case .ncaa: Color(rgb: "0071BC")
        }
    }

    var lightColor: Color {
        switch self {
        case .pwhl: Color(rgb: "C6AAFF")
        case .sdhl: Color(rgb: "FFE278")
        case .ncaa: Color(rgb: "8BD4FF")
        }
    }
}

struct LeaguePattern: View {
    let league: League

    var body: some View {
        Canvas { context, size in
            let x = size.width
            let y = size.height
            var lines = Path()
            switch league {
            case .pwhl:
                for offset in stride(from: -40.0, through: 128.0, by: 17.0) {
                    lines.move(to: CGPoint(x: x - offset, y: 0))
                    lines.addLine(to: CGPoint(x: x - offset - y * 0.65, y: y))
                }
            case .sdhl:
                for offset in stride(from: 0.0, through: 132.0, by: 22.0) {
                    lines.move(to: CGPoint(x: x - offset, y: 0))
                    lines.addLine(to: CGPoint(x: x - offset - 24, y: y * 0.5))
                    lines.addLine(to: CGPoint(x: x - offset, y: y))
                }
            case .ncaa:
                let center = CGPoint(x: x * 0.87, y: y * 0.64)
                for radius in [31.0, 57.0, 83.0] {
                    lines.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                                width: radius * 2, height: radius * 2))
                }
                lines.move(to: CGPoint(x: center.x, y: 0))
                lines.addLine(to: CGPoint(x: center.x, y: y))
            }
            context.stroke(lines, with: .color(league.lightColor.opacity(league == .sdhl ? 0.52 : 0.28)),
                           lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

struct TeamDisplay {
    let team: Game.Team
    let brand: TeamBrand?

    var name: String { brand?.shortName ?? team.name }
    var code: String { brand?.abbreviation ?? team.abbreviation ?? String(team.slug.prefix(3)).uppercased() }
    var primary: Color { brand.map { Color(rgb: $0.primaryColor) } ?? panel }
    var secondary: Color { brand.map { Color(rgb: $0.secondaryColor) } ?? ink }
}

struct TeamMark: View {
    let team: TeamDisplay
    let size: CGFloat
    var isFinalHero = false

    var body: some View {
        Group {
            if let brand = team.brand {
                Image(brand.logoAsset)
                    .resizable().scaledToFit()
                    .padding(size * 0.09)
                    .shadow(color: .white.opacity(isFinalHero ? 0.22 : 0.65),
                            radius: size * (isFinalHero ? 0.015 : 0.025))
            } else {
                Text(team.code)
                    .font(.headline(size * 0.27))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: isFinalHero ? size * 1.23 : size, height: size)
        .accessibilityHidden(true)
    }
}

struct ScoresView: View {
    @State private var day = ScoreDay.saturday
    @State private var filter: League?
    @State private var scores: [ScoreDay: SportAPI.Scores] = [:]
    @State private var errors: [ScoreDay: String] = [:]
    @State private var loads: [ScoreDay: Task<Void, Never>] = [:]
    private let api = SportAPI()

    private var mastheadLeague: League? { day == .replay ? .ncaa : filter }
    private var accent: Color { mastheadLeague?.lightColor ?? liveRed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    masthead
                    switchBar(ScoreDay.allCases, selection: day, title: \.tabName) { selection in
                        day = selection
                        filter = nil
                    }
                    scoreStatus
                    if let snapshot = scores[day] {
                        if day == .saturday {
                            let leagues = League.allCases.filter { $0 != .sdhl || snapshot.sdhl != nil }
                            switchBar([nil] + leagues.map(Optional.some), selection: filter,
                                      title: { $0?.shortName ?? "ALL" }) { filter = $0 }
                            ticker(snapshot)
                        }
                        groups(snapshot)
                    }
                }
            }
            .clipped()
            .foregroundStyle(.white)
            .background(ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                if api.key != nil { await load(day, refresh: true) }
            }
            .task(id: day) {
                await load(day)
            }
        }
    }

    @ViewBuilder
    private var scoreStatus: some View {
        let snapshot = scores[day]
        let error = errors[day]
        let isLoading = loads[day] != nil
        if error != nil || isLoading {
            VStack(alignment: .leading, spacing: 6) {
                if isLoading {
                    ProgressView(snapshot == nil ? "Loading scores" : "Checking for updated scores")
                        .tint(.white)
                } else if let error {
                    Text(error)
                    Button("Retry") {
                        let selectedDay = day
                        Task { await load(selectedDay, refresh: true) }
                    }
                    .fontWeight(.bold).foregroundStyle(lightLiveRed)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private var masthead: some View {
        let sdhl = filter == .sdhl ? scores[day]?.sdhl : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("WICE360")
                    .font(.headline(25)).tracking(-0.8)
                    .accessibilityLabel("wice360")
                Spacer()
                Text("WOMEN’S HOCKEY")
                    .font(.system(.caption2, design: .monospaced).bold()).tracking(1.1)
            }
            Rectangle().fill(.white.opacity(0.22)).frame(height: 1)
            Text(sdhl == nil ? day.title.uppercased() : "SDHL SCORES")
                .font(.headline(41)).accessibilityAddTraits(.isHeader)
            Text((sdhl?.dateLabel ?? day.fullDate).uppercased())
                .font(.system(.caption2, design: .monospaced).bold()).tracking(0.9)
            if sdhl != nil {
                Text("Demo scores: Svenska Ishockeyförbundet")
                    .font(.caption).foregroundStyle(.white.opacity(0.8))
            } else if let source = scores[day]?.source {
                Text("Scores: \(source.rawValue)")
                    .font(.caption).foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(16)
        .foregroundStyle(.white)
        .background {
            ZStack {
                LinearGradient(colors: [ink, mastheadLeague?.brandColor ?? Color(rgb: "492126")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let mastheadLeague { LeaguePattern(league: mastheadLeague) }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(accent).frame(height: 3) }
    }

    private func switchBar<Value: Hashable>(_ options: [Value], selection: Value,
                                             title: @escaping (Value) -> String,
                                             select: @escaping (Value) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                Button {
                    select(option)
                } label: {
                    Text(title(option))
                        .font(.system(.caption, design: .monospaced).bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selection == option ? panel : ink)
                        .foregroundStyle(selection == option ? .white : .white.opacity(0.72))
                        .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 1) }
                        .overlay(alignment: .bottom) {
                            if selection == option {
                                Rectangle().fill(accent).frame(height: 2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
    }

    private func ticker(_ snapshot: SportAPI.Scores) -> some View {
        let games = Game.tickerGames(snapshot.games, league: filter)
        let fillsWidth = games.count <= 3
        let tiles = HStack(alignment: .top, spacing: 0) {
            ForEach(games) { game in
                gameLink(game, snapshot: snapshot) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(game.statusLabel.uppercased())
                            .font(.system(.caption2, design: .monospaced).bold())
                            .foregroundStyle(game.statusLabel == "Live" ? lightLiveRed : game.league.slug.lightColor)
                        compactLine(.away, game, snapshot.teams)
                        compactLine(.home, game, snapshot.teams)
                        if filter == nil, game.league.slug == .sdhl, let demo = snapshot.sdhl {
                            Text(demo.date)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .frame(minWidth: fillsWidth ? 0 : 96, maxWidth: fillsWidth ? .infinity : 96)
                    .background {
                        LinearGradient(colors: [game.league.slug.brandColor.opacity(0.32), ink],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 1) }
                }
            }
        }
        return Group {
            if fillsWidth {
                tiles
            } else {
                ScrollView(.horizontal) { tiles }
                    .scrollIndicators(.hidden)
            }
        }
        .background(ink)
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
        .accessibilityHidden(true)
    }

    private func compactLine(_ side: Side, _ game: Game, _ teams: [Int: TeamBrand]) -> some View {
        let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
        return HStack(spacing: 4) {
            TeamMark(team: team, size: 17)
            Text(team.code).font(.headline(13)).lineLimit(1)
            Spacer(minLength: 1)
            Text(game[side].score.map(String.init) ?? "–").font(.headline(14)).monospacedDigit()
        }
    }

    private func groups(_ snapshot: SportAPI.Scores) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(League.allCases.filter { filter == nil || $0 == filter }, id: \.self) { league in
                let games = snapshot.games.filter { $0.league.slug == league }
                if !games.isEmpty {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(league.shortName).font(.headline(19))
                            if league == .sdhl, let demo = snapshot.sdhl {
                                Text("DEMO · \(demo.dateLabel.uppercased())")
                                    .font(.system(.caption2, design: .monospaced).bold())
                            }
                        }
                        Spacer()
                        Text("\(games.count) \(games.count == 1 ? "GAME" : "GAMES")")
                            .font(.system(.caption2, design: .monospaced).bold())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background {
                        ZStack {
                            LinearGradient(colors: [league.brandColor, ink], startPoint: .leading, endPoint: .trailing)
                            LeaguePattern(league: league)
                        }
                    }
                    .accessibilityAddTraits(.isHeader)
                    ForEach(games) { game in
                        gameLink(game, snapshot: snapshot) { scoreRow(game, teams: snapshot.teams) }
                    }
                    if league == .sdhl, let demo = snapshot.sdhl {
                        Link("Demo scores: Svenska Ishockeyförbundet", destination: demo.sourceURL)
                            .font(.caption).foregroundStyle(league.lightColor)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    }
                }
            }
        }
    }

    private func scoreRow(_ game: Game, teams: [Int: TeamBrand]) -> some View {
        HStack(spacing: 10) {
            VStack(spacing: 3) {
                ForEach(Side.allCases, id: \.self) { side in
                    let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
                    HStack(spacing: 8) {
                        TeamMark(team: team, size: 29)
                        Text(team.name.uppercased()).font(.headline(18))
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        if !game.isReplayable, let score = game[side].score {
                            Text(score, format: .number).font(.headline(20)).monospacedDigit()
                                .foregroundStyle(.white.opacity(game.hasLowerScore(side) ? 0.65 : 1))
                        } else if !game.isReplayable {
                            Text("–").font(.headline(20))
                        }
                    }
                }
            }
            Rectangle().fill(rule).frame(width: 1)
            VStack(alignment: .trailing, spacing: 4) {
                Text(game.isReplayable ? "REPLAY" : game.statusLabel.uppercased())
                    .font(.system(.caption2, design: .monospaced).bold())
                    .foregroundStyle(game.statusLabel == "Live" ? lightLiveRed : game.league.slug.lightColor)
                if let time = game.easternStartTime {
                    Text(time).font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
            .frame(minWidth: 66, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption2.bold()).foregroundStyle(.white.opacity(0.64))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(panel)
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
    }

    private func gameLink<Label: View>(_ game: Game, snapshot: SportAPI.Scores,
                                       @ViewBuilder label: () -> Label) -> some View {
        NavigationLink {
            if game.isReplayable {
                GameView(replay: Replay(game: game, enrichment: snapshot.replayEnrichment, source: snapshot.source),
                         teams: snapshot.teams, day: day)
            } else {
                FinalGameView(game: game, teams: snapshot.teams, day: day, source: snapshot.source,
                              sdhl: game.league.slug == .sdhl ? snapshot.sdhl : nil)
            }
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func load(_ day: ScoreDay, refresh: Bool = false) async {
        if let pending = loads[day] {
            await pending.value
            return
        }
        if !refresh, scores[day] != nil || errors[day] != nil { return }
        errors[day] = nil
        if scores[day] == nil { scores[day] = try? api.savedScores(day) }
        if let snapshot = scores[day], api.key == nil || (!refresh && snapshot.source == .cache) { return }
        let pending = Task { @MainActor in
            defer { loads[day] = nil }
            do {
                scores[day] = try await api.fetch(day)
            } catch {
                scores[day] = (try? api.savedScores(day)) ?? scores[day]
                errors[day] = api.key == nil ? error.localizedDescription :
                    "Couldn’t update scores. \(error.localizedDescription)"
            }
        }
        loads[day] = pending
        await pending.value
    }
}

struct GameTopLine: View {
    let league: League
    var backTitle = "Scores"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Button { dismiss() } label: {
                Label(backTitle, systemImage: "chevron.left").font(.subheadline.bold())
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            Spacer()
            Text(league.shortName).font(.headline(21)).tracking(0.6).foregroundStyle(league.lightColor)
            Rectangle().fill(league.lightColor).frame(width: 3, height: 15)
        }
        .padding(.horizontal, 16)
        .background(ink)
    }
}

struct GameHero: View {
    let game: Game
    let teams: [Int: TeamBrand]
    let day: ScoreDay
    let status: String
    let clock: String?
    var demoDate: String? = nil
    let scores: (Side) -> Int?

    private var league: League { game.league.slug }
    private var isFinalGameCentre: Bool { !game.isReplayable }
    private var dateLine: String {
        let date = (demoDate ?? day.fullDate).uppercased()
        guard isFinalGameCentre, let time = game.easternStartTime else { return date }
        return "\(date) · \(time)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("GAME CENTRE").font(.headline(26)).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(status.uppercased())
                    .font(.system(.caption2, design: .monospaced).bold())
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(clock != nil || status == "Live" ? liveRed : league.brandColor)
            }
            Text(dateLine)
                .font(.system(.caption2, design: .monospaced).bold()).tracking(0.7)
            HStack(spacing: 0) {
                teamPanel(.away)
                Rectangle().fill(.white.opacity(0.45)).frame(width: 1)
                teamPanel(.home)
            }
            .fixedSize(horizontal: false, vertical: true)
            .overlay { Rectangle().strokeBorder(.white.opacity(0.28), lineWidth: 1).allowsHitTesting(false) }
            if let clock {
                Text(clock).font(.headline(20)).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if (!isFinalGameCentre || demoDate != nil), let venue = game.venue {
                Text(venue).font(.caption).foregroundStyle(.white.opacity(0.78))
            }
        }
        .padding(16)
        .background {
            ZStack {
                LinearGradient(colors: [ink, league.brandColor.opacity(0.76)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                LeaguePattern(league: league)
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(league.lightColor).frame(height: 2) }
    }

    private func teamPanel(_ side: Side) -> some View {
        let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
        return VStack(spacing: 5) {
            HStack(spacing: 8) {
                TeamMark(team: team, size: isFinalGameCentre ? 65 : 52, isFinalHero: isFinalGameCentre)
                Text(scores(side).map(String.init) ?? "–")
                    .font(.headline(46)).monospacedDigit()
                    .foregroundStyle(.white.opacity(isFinalGameCentre && game.hasLowerScore(side) ? 0.72 : 1))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            Text(team.name.uppercased()).font(.headline(20))
                .lineLimit(2, reservesSpace: true).minimumScaleFactor(0.72)
            Text(side == .away ? "AWAY" : "HOME")
                .font(.system(.caption2, design: .monospaced).bold()).tracking(1)
                .foregroundStyle(.white.opacity(0.82))
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 10).padding(.horizontal, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [team.primary, team.secondary, ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(ink.opacity(0.62))
        }
        .accessibilityElement(children: .combine)
    }
}

struct PeriodTable: View {
    let game: Game
    let teams: [Int: TeamBrand]
    var includeShots = false
    var shots: (Side) -> Int? = { _ in nil }

    private var showShootout: Bool { game.away.shootout != nil || game.home.shootout != nil }

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 9) {
            GridRow {
                Text("TEAM").gridColumnAlignment(.leading)
                ForEach(game.periodLabels, id: \.self) { Text($0) }
                if showShootout { Text("SO") }
                Text("TOTAL")
                if includeShots { Text("SOG") }
            }
            .font(.system(.caption2, design: .monospaced).bold())
            .foregroundStyle(.white.opacity(0.7))
            Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
            ForEach(Side.allCases, id: \.self) { side in
                GridRow {
                    let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
                    HStack(spacing: 6) {
                        TeamMark(team: team, size: 24)
                        Text(team.code)
                    }
                    ForEach(game.periodLabels.indices, id: \.self) { index in
                        let values = game[side].periods ?? []
                        Text(values.indices.contains(index) ? String(values[index]) : "–")
                    }
                    if showShootout { Text(game[side].shootout.map(String.init) ?? "–") }
                    Text(game[side].score.map(String.init) ?? "–")
                        .foregroundStyle(game.league.slug.lightColor.opacity(
                            !game.isReplayable && game.hasLowerScore(side) ? 0.72 : 1
                        ))
                    if includeShots { Text(shots(side).map(String.init) ?? "–") }
                }
            }
        }
        .font(.headline(16)).monospacedDigit()
    }
}

struct FinalGameView: View {
    let game: Game
    let teams: [Int: TeamBrand]
    let day: ScoreDay
    let source: ScoreSource
    let sdhl: SDHLSnapshot?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GameTopLine(league: game.league.slug)
                GameHero(game: game, teams: teams, day: day, status: game.statusLabel,
                         clock: nil, demoDate: sdhl?.dateLabel) { game[$0].score }
                VStack(alignment: .leading, spacing: 14) {
                    Text("SCORING BY PERIOD").font(.headline(23)).accessibilityAddTraits(.isHeader)
                    PeriodTable(game: game, teams: teams, includeShots: game.home.demoShots != nil) { game[$0].demoShots }
                    if let sdhl {
                        Link("Demo box score: Svenska Ishockeyförbundet", destination: game.demoBoxScoreURL ?? sdhl.sourceURL)
                            .font(.caption).foregroundStyle(game.league.slug.lightColor)
                    } else {
                        boxScoreNote
                        Text("Scores: \(source.rawValue)").font(.caption).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(panel)
            }
        }
        .clipped()
        .foregroundStyle(.white)
        .background(ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var boxScoreNote: some View {
        let venue = game.venue?.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 6) {
            Text("BOX SCORE DETAILS").font(.headline(18)).accessibilityAddTraits(.isHeader)
            if let venue, !venue.isEmpty {
                Text("Venue: \(venue)").font(.subheadline.bold())
            } else {
                Text("Venue unavailable in the feed.").font(.subheadline)
            }
            Text("SportAPI.ai doesn’t provide goal scorers, shots on goal, or penalties for this game.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.78))
            if day == .saturday && game.league.slug == .ncaa {
                Text("Player stats are also unavailable.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.78))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ink)
        .overlay(alignment: .leading) {
            Rectangle().fill(game.league.slug.lightColor).frame(width: 2)
        }
    }
}
