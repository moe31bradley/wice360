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

extension View {
    func displayFont(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> some View {
        modifier(DisplayFont(size, relativeTo: style))
    }
}

private struct DisplayFont: ViewModifier {
    @ScaledMetric private var size: CGFloat

    init(_ size: CGFloat, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: .black).width(.condensed))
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
    var spokenName: String { brand?.name ?? team.name }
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
                    .font(.system(size: size * 0.27, weight: .black).width(.condensed))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: isFinalHero ? size * 1.23 : size, height: size)
        .accessibilityHidden(true)
    }
}

struct ScoresView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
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
                    switchBar(ScoreDay.allCases, selection: day, title: \.tabName, spokenTitle: \.fullDate) { selection in
                        day = selection
                        filter = nil
                    }
                    scoreStatus
                    if let snapshot = scores[day] {
                        if day == .saturday {
                            let leagues = League.allCases.filter { $0 != .sdhl || snapshot.sdhl != nil }
                            switchBar([nil] + leagues.map(Optional.some), selection: filter,
                                      title: { $0?.shortName ?? "ALL" },
                                      spokenTitle: { $0?.name ?? "All leagues" }) { filter = $0 }
                            if !typeSize.isAccessibilitySize { ticker(snapshot) }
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
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout())
            layout {
                Text("WICE360")
                    .displayFont(25, relativeTo: .title2).tracking(-0.8)
                    .accessibilityLabel("wice360")
                if !typeSize.isAccessibilitySize { Spacer() }
                Text("WOMEN’S HOCKEY")
                    .font(.system(.caption2, design: .monospaced).bold()).tracking(1.1)
            }
            Rectangle().fill(.white.opacity(0.22)).frame(height: 1)
            Text(sdhl == nil ? day.title.uppercased() : "SDHL SCORES")
                .displayFont(41, relativeTo: .largeTitle).accessibilityAddTraits(.isHeader)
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
                                             spokenTitle: @escaping (Value) -> String,
                                             select: @escaping (Value) -> Void) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 1))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(options, id: \.self) { option in
                Button {
                    select(option)
                } label: {
                    Text(title(option))
                        .font(.system(.caption, design: .monospaced).bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4).padding(.vertical, 6)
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
                .accessibilityLabel(spokenTitle(option))
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(rule).frame(height: 1) }
    }

    private func ticker(_ snapshot: SportAPI.Scores) -> some View {
        let games = Game.tickerGames(snapshot.games, league: filter)
        let fillsWidth = games.count <= 3
        let tileWidth: CGFloat = 112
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
                    .frame(minWidth: fillsWidth ? 0 : tileWidth, maxWidth: fillsWidth ? .infinity : tileWidth)
                    .background {
                        LinearGradient(colors: [game.league.slug.brandColor.opacity(0.32), ink],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    .overlay(alignment: .trailing) { Rectangle().fill(rule).frame(width: 1) }
                    .contentShape(Rectangle())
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
            Text(team.code).lineLimit(1).minimumScaleFactor(0.75)
                .displayFont(13, relativeTo: .caption)
            Spacer(minLength: 1)
            Text(game[side].score.map(String.init) ?? "–").monospacedDigit().displayFont(14, relativeTo: .caption)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func groups(_ snapshot: SportAPI.Scores) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(League.allCases.filter { filter == nil || $0 == filter }, id: \.self) { league in
                let games = snapshot.games.filter { $0.league.slug == league }
                if !games.isEmpty {
                    let demo = league == .sdhl ? snapshot.sdhl : nil
                    let headerLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 8))
                    headerLayout {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(league.shortName).displayFont(19)
                            if let demo {
                                Text("DEMO · \(demo.dateLabel.uppercased())")
                                    .font(.system(.caption2, design: .monospaced).bold())
                            }
                        }
                        if !typeSize.isAccessibilitySize { Spacer() }
                        Text("\(games.count) \(games.count == 1 ? "GAME" : "GAMES")")
                            .font(.system(.caption2, design: .monospaced).bold())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background {
                        ZStack {
                            LinearGradient(colors: [league.brandColor, ink], startPoint: .leading, endPoint: .trailing)
                            LeaguePattern(league: league)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(league.name), \(games.count) \(games.count == 1 ? "game" : "games")\(demo.map { ", demo scores, \($0.dateLabel)" } ?? "")")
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
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            VStack(spacing: 3) {
                ForEach(Side.allCases, id: \.self) { side in
                    let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
                    HStack(spacing: 8) {
                        TeamMark(team: team, size: 29)
                        Text(team.name.uppercased()).displayFont(18)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        if !game.isReplayable, let score = game[side].score {
                            Text(score, format: .number).monospacedDigit().displayFont(20)
                                .foregroundStyle(.white.opacity(game.hasLowerScore(side) ? 0.65 : 1))
                        } else if !game.isReplayable {
                            Text("–").displayFont(20)
                        }
                    }
                }
            }
            if !typeSize.isAccessibilitySize { Rectangle().fill(rule).frame(width: 1) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                Text(game.isReplayable ? "REPLAY" : game.statusLabel.uppercased())
                    .font(.system(.caption2, design: .monospaced).bold())
                    .foregroundStyle(game.statusLabel == "Live" ? lightLiveRed : game.league.slug.lightColor)
                if let time = game.easternStartTime {
                    Text(time).font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
            .frame(minWidth: typeSize.isAccessibilitySize ? nil : 66, alignment: .trailing)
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
        .accessibilityLabel(matchupLabel(game, teams: snapshot.teams))
        .accessibilityHint(game.isReplayable ? "Opens the replay" : "Opens the game centre")
    }

    private func matchupLabel(_ game: Game, teams: [Int: TeamBrand]) -> String {
        let matchup = game.accessibilityMatchup(away: TeamDisplay(team: game.away, brand: teams[game.away.id]).spokenName,
                                                home: TeamDisplay(team: game.home, brand: teams[game.home.id]).spokenName)
        return game.easternStartTime.map { "\(matchup), \($0)" } ?? matchup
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        layout {
            Button { dismiss() } label: {
                Label(backTitle, systemImage: "chevron.left").font(.subheadline.bold())
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to scores")
            if !typeSize.isAccessibilitySize { Spacer() }
            Text(league.shortName).displayFont(21).tracking(0.6).foregroundStyle(league.lightColor)
                .accessibilityLabel(league.name)
            if !typeSize.isAccessibilitySize { Rectangle().fill(league.lightColor).frame(width: 3, height: 15) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
    var spokenClock: String? = nil
    var demoDate: String? = nil
    let scores: (Side) -> Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var league: League { game.league.slug }
    private var isFinalGameCentre: Bool { !game.isReplayable }
    private var dateLine: String {
        let date = (demoDate ?? day.fullDate).uppercased()
        guard isFinalGameCentre, let time = game.easternStartTime else { return date }
        return "\(date) · \(time)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let headerLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout())
            headerLayout {
                Text("GAME CENTRE").displayFont(26, relativeTo: .title2).accessibilityAddTraits(.isHeader)
                if !typeSize.isAccessibilitySize { Spacer() }
                Text(status.uppercased())
                    .font(.system(.caption2, design: .monospaced).bold())
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(clock != nil || status == "Live" ? liveRed : league.brandColor)
                    .accessibilityLabel(clock == nil && status == game.statusLabel ? game.spokenStatus : status)
            }
            Text(dateLine)
                .font(.system(.caption2, design: .monospaced).bold()).tracking(0.7)
            let teamLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 1))
                : AnyLayout(HStackLayout(spacing: 0))
            teamLayout {
                teamPanel(.away)
                if !typeSize.isAccessibilitySize { Rectangle().fill(.white.opacity(0.45)).frame(width: 1) }
                teamPanel(.home)
            }
            .fixedSize(horizontal: false, vertical: true)
            .overlay { Rectangle().strokeBorder(.white.opacity(0.28), lineWidth: 1).allowsHitTesting(false) }
            if let clock {
                Text(clock).monospacedDigit().displayFont(20)
                    .accessibilityLabel(spokenClock ?? clock)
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
        let score = scores(side)
        let role = side == .away ? "Away" : "Home"
        let compact = typeSize.isAccessibilitySize
        return VStack(alignment: compact ? .leading : .center, spacing: 5) {
            if !compact {
                HStack(spacing: 8) {
                    TeamMark(team: team, size: isFinalGameCentre ? 65 : 52, isFinalHero: isFinalGameCentre)
                    heroScore(score, side: side)
                }
            }
            VStack(alignment: compact ? .leading : .center, spacing: 5) {
                Text(team.name.uppercased())
                     .lineLimit(compact ? nil : 2)
                     .minimumScaleFactor(compact ? 1 : 0.72)
                    .displayFont(20).fixedSize(horizontal: false, vertical: true)
                let roleLabel = Text(role.uppercased())
                    .font(.system(.caption2, design: .monospaced).bold()).tracking(1)
                    .foregroundStyle(.white.opacity(0.82))
                if compact {
                    HStack(spacing: 8) {
                        TeamMark(team: team, size: 37, isFinalHero: isFinalGameCentre)
                        roleLabel
                        Spacer(minLength: 0)
                        heroScore(score, side: side)
                    }
                } else {
                    roleLabel
                }
            }
        }
        .multilineTextAlignment(compact ? .leading : .center)
        .padding(.vertical, 10).padding(.horizontal, compact ? 10 : 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [team.primary, team.secondary, ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(ink.opacity(0.62))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(team.spokenName), \(role.lowercased()), \(score.map(String.init) ?? "score unavailable")")
    }

    private func heroScore(_ score: Int?, side: Side) -> some View {
        Text(score.map(String.init) ?? "–").monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.75)
            .displayFont(typeSize.isAccessibilitySize ? 32 : 46, relativeTo: .title)
            .foregroundStyle(.white.opacity(isFinalGameCentre && game.hasLowerScore(side) ? 0.72 : 1))
    }
}

struct PeriodTable: View {
    let game: Game
    let teams: [Int: TeamBrand]
    var includeShots = false
    var shots: (Side) -> Int? = { _ in nil }
    @Environment(\.dynamicTypeSize) private var typeSize

    private var showShootout: Bool { game.away.shootout != nil || game.home.shootout != nil }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(Side.allCases, id: \.self) { side in
                        let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
                        VStack(alignment: .leading, spacing: 6) {
                            Text(team.name).displayFont(18)
                            ForEach(columns(for: side), id: \.title) { column in
                                Text("\(column.title): \(column.value.map(String.init) ?? "–")")
                                    .font(.body.monospacedDigit())
                            }
                        }
                    }
                }
            } else {
                grid
            }
        }
        .accessibilityRepresentation {
            VStack {
                ForEach(Side.allCases, id: \.self) { side in
                    let team = TeamDisplay(team: game[side], brand: teams[game[side].id])
                    let values = columns(for: side).map { "\($0.title): \($0.value.map(String.init) ?? "unavailable")" }
                    Text(([team.spokenName] + values).joined(separator: ", "))
                }
            }
        }
    }

    private func columns(for side: Side) -> [(title: String, value: Int?)] {
        let values = game[side].periods ?? []
        var columns = game.periodLabels.indices.map { index in
            (title: Game.spokenPeriod(index), value: values.indices.contains(index) ? values[index] : nil)
        }
        if showShootout { columns.append(("Shootout", game[side].shootout)) }
        columns.append(("Total", game[side].score))
        if includeShots { columns.append(("Shots on goal", shots(side))) }
        return columns
    }

    private var grid: some View {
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
        .monospacedDigit().displayFont(16, relativeTo: .subheadline)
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
                    Text("SCORING BY PERIOD").displayFont(23, relativeTo: .title3).accessibilityAddTraits(.isHeader)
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
            Text("BOX SCORE DETAILS").displayFont(18).accessibilityAddTraits(.isHeader)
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
