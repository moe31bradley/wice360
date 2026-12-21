import SwiftUI

let ink = Color(rgb: "101115")
let panel = Color(rgb: "1B1D23")
let paper = Color(rgb: "F2F2EF")
let rule = Color(rgb: "D4D4D0")
let liveRed = Color(rgb: "C9232C")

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
    var onDarkBackground = false

    var body: some View {
        Group {
            if let brand = team.brand {
                Image(brand.logoAsset)
                    .resizable().scaledToFit()
                    .padding(size * 0.09)
                    .shadow(color: onDarkBackground ? .white.opacity(0.65) : .clear,
                            radius: size * 0.025)
            } else {
                Text(team.code)
                    .font(.headline(size * 0.27))
                    .foregroundStyle(onDarkBackground ? .white : ink)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct ScoresView: View {
    @State private var day = ScoreDay.saturday
    @State private var filter: League?
    @State private var scores: [ScoreDay: SportAPI.Scores] = [:]
    @State private var errors: [ScoreDay: String] = [:]
    private let api = SportAPI()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    masthead
                    switchBar(ScoreDay.allCases, selection: day, title: \.tabName) { selection in
                        day = selection
                        filter = nil
                    }
                    if let snapshot = scores[day] {
                        if day == .saturday {
                            let leagues = League.allCases.filter { $0 != .sdhl || snapshot.sdhl != nil }
                            switchBar([nil] + leagues.map(Optional.some), selection: filter,
                                      title: { $0?.shortName ?? "ALL" }) { filter = $0 }
                            ticker(snapshot)
                        }
                        groups(snapshot)
                        if filter != .sdhl {
                            Text("Scores: \(snapshot.source.rawValue)")
                                .font(.caption).foregroundStyle(ink.opacity(0.65))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                        }
                    } else if errors[day] == nil {
                        ProgressView("Loading scores").padding(36)
                    }
                    if let error = errors[day] {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(error).font(.subheadline)
                            Button("Retry") { Task { await load(day, refresh: true) } }
                                .font(.caption.bold()).foregroundStyle(liveRed)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    }
                }
            }
            .clipped()
            .foregroundStyle(ink)
            .background(paper.ignoresSafeArea(edges: .bottom))
            .background(ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                if api.key != nil { await load(day, refresh: true) }
            }
            .task(id: day) {
                let selectedDay = day
                if scores[selectedDay] == nil { await load(selectedDay) }
            }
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
        }
        .padding(16)
        .foregroundStyle(.white)
        .background {
            ZStack {
                LinearGradient(colors: [ink, (filter?.brandColor ?? Color(rgb: "492126")).opacity(0.94)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let filter { LeaguePattern(league: filter) }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(filter?.brandColor ?? liveRed).frame(height: 3) }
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
                        .background(selection == option ? ink : Color.clear)
                        .foregroundStyle(selection == option ? .white : ink)
                        .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 1) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
    }

    private func ticker(_ snapshot: SportAPI.Scores) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Game.tickerGames(snapshot.games, league: filter)) { game in
                    gameLink(game, snapshot: snapshot) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(game.statusLabel.uppercased())
                                .font(.system(.caption2, design: .monospaced).bold())
                                .foregroundStyle(game.statusLabel == "Live" ? liveRed : game.league.slug.brandColor)
                            compactLine(.away, game, snapshot.teams)
                            compactLine(.home, game, snapshot.teams)
                            if filter == nil, game.league.slug == .sdhl, let demo = snapshot.sdhl {
                                Text(demo.date)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(ink)
                            }
                        }
                        .padding(.horizontal, 11).padding(.vertical, 7)
                        .frame(width: 104)
                        .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 1) }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(.white)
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
                            .font(.caption).foregroundStyle(ink)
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
                            let won = score > (game[side == .home ? .away : .home].score ?? score)
                            Text(score, format: .number).font(.headline(20)).monospacedDigit()
                                .foregroundStyle(won ? ink : ink.opacity(0.67))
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
                    .foregroundStyle(game.isReplayable || game.statusLabel == "Live" ? liveRed : ink)
                Image(systemName: "arrow.up.right")
                    .font(.caption2.bold()).foregroundStyle(ink.opacity(0.62))
                    .accessibilityHidden(true)
            }
            .frame(width: 66, alignment: .trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(.white)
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
        do {
            let response = try await api.load(day, refresh: refresh)
            guard !Task.isCancelled else { return }
            scores[day] = response
            errors[day] = nil
        } catch {
            guard !Task.isCancelled else { return }
            errors[day] = error.localizedDescription
        }
    }
}

struct GameTopLine: View {
    let league: League
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Button { dismiss() } label: {
                Label("Scores", systemImage: "chevron.left").font(.subheadline.bold())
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
            Text((demoDate ?? day.fullDate).uppercased())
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
            if let venue = game.venue {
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
            TeamMark(team: team, size: 65, onDarkBackground: true)
            Text(scores(side).map(String.init) ?? "–")
                .font(.headline(53)).monospacedDigit()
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
                        TeamMark(team: team, size: 24, onDarkBackground: true)
                        Text(team.code)
                    }
                    ForEach(game.periodLabels.indices, id: \.self) { index in
                        let values = game[side].periods ?? []
                        Text(values.indices.contains(index) ? String(values[index]) : "–")
                    }
                    if showShootout { Text(game[side].shootout.map(String.init) ?? "–") }
                    Text(game[side].score.map(String.init) ?? "–").foregroundStyle(game.league.slug.lightColor)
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
}
