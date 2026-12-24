import SwiftUI
import SwiftData

/// Screen D (iPad): a two-pane table-glance layout. The iPad sits on the
/// game table where the whole table can read it, so it gets more than the
/// iPhone's single scrolling list — a fixed-width "standings panel" (same
/// data as `GameView`'s standings list, at table-readable scale) sits beside
/// the full-history scorepad grid. `GameView` decides which to show, keyed
/// off `.regular` horizontal size class (iPad is always regular-width, in
/// both orientations).
struct ScorepadGridView: View {
    @Bindable var game: Game
    @State private var navigateToRoundEntry = false
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedRoundNumber: Int?
    @State private var showUndoConfirm = false

    /// Drives the Trends block's Announce/Stop toggle button — observed so
    /// the label/icon flip live as the broadcast plays and finishes. Same
    /// pattern as `GameView`'s iPhone Trends section.
    @ObservedObject private var announcer = AnnouncerPlayer.shared

    /// Fixed width of the leading "RND" column, matching the mockup's
    /// `grid-template-columns` anatomy, rescaled for the iPad pane.
    private let roundColumnWidth: CGFloat = 64
    private let outerHPadding: CGFloat = 20
    private let standingsPanelWidth: CGFloat = 400

    // Font sizes scale with Dynamic Type; the fixed geometry above (column
    // width, panel width, outer padding) stays put per the iPad layout
    // spec — only text (and the rank-circle diameter it sits beside) grows.
    @ScaledMetric(relativeTo: .body) private var rankCircleSize: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var rankNumberSize: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var standingNameSize: CGFloat = 20
    @ScaledMetric(relativeTo: .caption) private var standingStarSize: CGFloat = 12
    @ScaledMetric(relativeTo: .subheadline) private var standingSubtitleSize: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var standingDeltaSize: CGFloat = 14
    @ScaledMetric(relativeTo: .largeTitle) private var standingTotalSize: CGFloat = 36
    @ScaledMetric(relativeTo: .caption) private var headerRndSize: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var headerNameSize: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var headerStarSize: CGFloat = 13
    @ScaledMetric(relativeTo: .subheadline) private var rowNumberSize: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var cellValueSize: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var cellCumulativeSize: CGFloat = 13
    @ScaledMetric(relativeTo: .subheadline) private var totalLabelSize: CGFloat = 15
    @ScaledMetric(relativeTo: .largeTitle) private var totalScoreSize: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var totalStarSize: CGFloat = 15
    @ScaledMetric(relativeTo: .caption) private var trendsHeaderSize: CGFloat = 12

    private enum RowKind {
        /// `deltas[i]` is `nil` when `Round.score(for:)` can't find an entry
        /// for that player — i.e. a round predating a mid-game-added
        /// player — rendered as "—" rather than a misleading "+0".
        case completed(deltas: [Int?], cumulative: [Int])
        case current
        case future
    }

    private struct RoundRow: Identifiable {
        let id: Int
        let roundNumber: Int
        let kind: RowKind
    }

    private var participants: [Participant] { game.participants }

    private var completedRoundCount: Int {
        game.orderedRounds.filter { $0.phase == .complete }.count
    }

    private var totals: [Int] {
        participants.map { game.runningTotal(for: $0.playerId) }
    }

    /// Seat indices currently tied for the lead. Empty until at least one
    /// round has been completed, so an all-zero opening board shows no star.
    private var leaderIndices: Set<Int> {
        completedRoundCount == 0 ? [] : Set(WizardEngine.winners(totals: totals))
    }

    /// Same derivation `GameView`'s iPhone standings list uses — see
    /// `StandingsCalculator` in `Theme.swift`.
    private var standings: [GameStanding] {
        StandingsCalculator.standings(for: game)
    }

    /// The line under each player's name, same derivation as the iPhone
    /// standings (see `GameTrends.standingSubtexts`).
    private var standingSubtexts: [UUID: String] {
        GameTrends.standingSubtexts(for: game, standings: standings, in: modelContext)
    }

    /// What the Trends block shows — same derivation `GameView`'s iPhone
    /// Trends section uses, via `GameTrends` in `GameTrends.swift`, so
    /// both panes always agree.
    private var displayedInsights: [GameInsights.Insight] {
        GameTrends.displayed(for: game, in: modelContext).insights
    }

    /// Toggles the Trends block's single table-wide broadcast — identical
    /// logic to `GameView`'s `toggleAnnounce`, including the round-zero
    /// pregame branch.
    private func toggleAnnounce() {
        guard let settings = try? AppSettings.fetchOrCreate(in: modelContext) else { return }
        if completedRoundCount == 0 {
            // Round zero gets the short call: champ nod, one joke, "deal!"
            // — the full broadcast was too long with nothing yet to say.
            let champName = GameTrends.displayed(for: game, in: modelContext).champName
            announcer.togglePregame(
                champName: champName,
                voice: settings.announcerVoiceSelection,
                extraLines: settings.announcerExtraLines
            )
        } else {
            // Standings are already sorted best to worst (see
            // `StandingsCalculator`) — the Score Rundown broadcast reads
            // them in that exact order, so it never disagrees with what's
            // on screen.
            announcer.toggleRoundUpdate(
                roundNumber: completedRoundCount,
                standings: standings.map { (name: $0.name, total: $0.total) },
                insights: displayedInsights,
                voice: settings.announcerVoiceSelection,
                extraLines: settings.announcerExtraLines
            )
        }
    }

    /// The most recently completed round, if any — Undo reopens exactly
    /// this one, per `Game.reopenLastCompletedRound`.
    private var lastCompletedRoundNumber: Int? {
        game.orderedRounds.last { $0.phase == .complete }?.roundNumber
    }

    /// One `RoundRow` per round number 1...totalRounds, built by walking
    /// completed rounds in order and accumulating each player's running
    /// total via `Round.score(for:)` — the same derivation `Game` itself
    /// uses, never hand-computed here.
    private var rows: [RoundRow] {
        let ordered = game.orderedRounds
        let current = game.currentRoundNumber
        var running = [Int](repeating: 0, count: participants.count)
        var result: [RoundRow] = []

        for n in 1...max(game.totalRounds, 1) {
            if let round = ordered.first(where: { $0.roundNumber == n }), round.phase == .complete {
                var deltas: [Int?] = []
                deltas.reserveCapacity(participants.count)
                for (i, participant) in participants.enumerated() {
                    let delta = round.score(for: participant.playerId)
                    deltas.append(delta)
                    running[i] += delta ?? 0
                }
                result.append(RoundRow(id: n, roundNumber: n, kind: .completed(deltas: deltas, cumulative: running)))
            } else if n == current {
                result.append(RoundRow(id: n, roundNumber: n, kind: .current))
            } else {
                result.append(RoundRow(id: n, roundNumber: n, kind: .future))
            }
        }
        return result
    }

    var body: some View {
        HStack(spacing: 0) {
            standingsPanel
                .frame(width: standingsPanelWidth)

            Rectangle()
                .fill(Color(.separator))
                .frame(width: 1)

            scorepadPane
        }
        .background(PaperBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                AppearanceToggleButton()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                GameOptionsMenu(game: game)
            }
            if lastCompletedRoundNumber != nil {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showUndoConfirm = true
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .toolbarInk()
                    }
                    .accessibilityLabel("Reopen last round")
                }
            }
        }
        .confirmationDialog(
            "Reopen Round \(lastCompletedRoundNumber ?? 0)?",
            isPresented: $showUndoConfirm,
            titleVisibility: .visible
        ) {
            Button("Reopen Round", role: .destructive) {
                game.reopenLastCompletedRound()
                modelContext.saveNow()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll be able to re-enter its bids and tricks. Totals update automatically.")
        }
        .navigationDestination(isPresented: $navigateToRoundEntry) {
            RoundEntryView(game: game, roundNumber: game.currentRoundNumber)
        }
        .navigationDestination(item: $selectedRoundNumber) { roundNumber in
            RoundEntryView(game: game, roundNumber: roundNumber)
        }
    }

    private var subtitleText: String {
        let n = game.currentRoundNumber
        let cards = game.cards(forRound: n)
        return Count.roundOf(n, game.totalRounds) + " \u{00B7} " + String(localized: "deal \(cards) cards each")
    }

    // MARK: - Left pane: standings panel

    /// The whole table can read this from across the table, so every
    /// element here is a step up from the iPhone standings row: 34pt rank
    /// circles, 20pt names, 36pt totals. Scrolls when the table
    /// overflows the panel; the CTA stays pinned below regardless.
    private var standingsPanel: some View {
        let subtexts = standingSubtexts
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(
                        eyebrow: nil,
                        title: String(localized: "Scoreboard"),
                        titleSize: 34
                    )
                    .padding(.horizontal, outerHPadding)

                    NextHandCard(game: game)
                        .padding(.horizontal, outerHPadding)
                        .padding(.top, 4)

                    HStack(alignment: .firstTextBaseline) {
                        Text("Standings")
                            .font(.system(size: trendsHeaderSize, weight: .bold))
                            .textCase(.uppercase)
                            .foregroundStyle(Color.paperSecondary)
                        Spacer()
                        if completedRoundCount > 0 {
                            StandingsColumnsCaption()
                        }
                    }
                    .padding(.horizontal, outerHPadding + 4)
                    .padding(.top, 16)

                    VStack(spacing: 0) {
                        ForEach(Array(standings.enumerated()), id: \.element.id) { index, standing in
                            standingRow(standing, subtext: subtexts[standing.id])
                            if index < standings.count - 1 {
                                Rectangle()
                                    .fill(Color(.separator).opacity(0.5))
                                    .frame(height: 0.5)
                                    .padding(.leading, 16)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.cardSurface)
                    )
                    .warmCardShadow()
                    .padding(.horizontal, outerHPadding)
                    .padding(.top, 8)

                    // The commentary hero, directly under the standings.
                    // The old Trends list is gone: each player's story
                    // now sits under their name in the rows above.
                    if !displayedInsights.isEmpty {
                        AnnounceHeroButton(isPlaying: announcer.isPlaying, roundNumber: completedRoundCount, action: toggleAnnounce)
                            .padding(.horizontal, outerHPadding)
                            .padding(.top, 14)
                    }
                }
                .padding(.bottom, 12)
            }

            ScoreboardDock(game: game) {
                navigateToRoundEntry = true
            }
            .padding(outerHPadding)
        }
    }

    /// One standings-panel row: 34pt rank circle (leader gets the brass-gold
    /// tint + brass-gold number), 20pt bold name with an inline star for the
    /// leader, a 14pt "Leader"/"X behind" subtitle, a 14pt delta chip, and
    /// the 36pt heavy monospaced total.
    private func standingRow(_ standing: GameStanding, subtext: String?) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(standing.isLeader ? Color.brassGold.opacity(0.22) : Color.warmDisabled.opacity(0.55))
                Text("\(standing.rank)")
                    .font(.system(size: rankNumberSize, weight: .bold))
                    .foregroundStyle(standing.isLeader ? Color.brassGold : .secondary)
            }
            .frame(width: rankCircleSize, height: rankCircleSize)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(standing.name)
                        .font(.system(size: standingNameSize, weight: .bold))
                    if standing.isLeader {
                        Image(systemName: "star.fill")
                            .font(.system(size: standingStarSize))
                            .foregroundStyle(Color.brassGold)
                    }
                }
                if let subtext {
                    Text(subtext)
                        .font(.system(size: standingSubtitleSize, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                if let delta = standing.delta {
                    Text(ScoreFormat.delta(delta))
                        .font(.system(size: standingDeltaSize, weight: .bold))
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(delta >= 0 ? Color.feltGreen.opacity(0.14) : Color.terracotta.opacity(0.13))
                        .foregroundStyle(delta >= 0 ? Color.feltGreen : Color.terracotta)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                Text(ScoreFormat.score(standing.total))
                    .font(.system(size: standingTotalSize, weight: .heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(standing.spokenSummary(subtext: subtext))
    }

    // MARK: - Right pane: scorepad grid

    private var scorepadPane: some View {
        VStack(spacing: 0) {
            ScreenHeader(eyebrow: nil, title: String(localized: "Scorepad"), subtitle: subtitleText, titleSize: 34)
                .padding(.horizontal, outerHPadding)

            // The grid itself lives on a card "sheet" (same surface as the
            // standings/trends cards) rather than bare on the page: its
            // dense `.primary`/`.secondary` type is tuned for a card-light
            // surface and would go illegible straight on the dark-page
            // themes' felt/walnut backgrounds. On Parchment it reads as a
            // paper scorepad sheet lying on the table.
            scorepadSheet
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.cardSurface)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .warmCardShadow()
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    /// Up to 6 players share the pane's width. A bigger table gets
    /// fixed-minimum columns and scrolls sideways, header and totals
    /// included, so no name or score is squeezed out.
    @ViewBuilder
    private var scorepadSheet: some View {
        if participants.count > 6 {
            GeometryReader { geo in
                let needed = roundColumnWidth + outerHPadding * 2 + CGFloat(participants.count) * 88
                ScrollView(.horizontal) {
                    scorepadColumns
                        .frame(width: max(geo.size.width, needed), height: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        } else {
            scorepadColumns
        }
    }

    private var scorepadColumns: some View {
        VStack(spacing: 0) {
            headerRow
                .padding(.horizontal, outerHPadding)
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color(.separator)).frame(height: 1)
                }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        rowView(row)
                    }
                }
                .padding(.horizontal, outerHPadding)
            }

            totalRow
                .padding(.horizontal, outerHPadding)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color(.separator)).frame(height: 1)
                }
        }
    }

    // MARK: - Header row

    private var headerRow: some View {
        HStack(spacing: 0) {
            Text("RND")
                .font(.system(size: headerRndSize, weight: .bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: roundColumnWidth, alignment: .leading)

            ForEach(Array(participants.enumerated()), id: \.offset) { index, participant in
                HStack(spacing: 4) {
                    Text(participant.displayNameSnapshot)
                        .font(.system(size: headerNameSize, weight: .heavy))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if leaderIndices.contains(index) {
                        Image(systemName: "star.fill")
                            .font(.system(size: headerStarSize))
                            .foregroundStyle(Color.brassGold)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(participants.map(\.displayNameSnapshot).joined(separator: ", "))
    }

    // MARK: - Body rows

    @ViewBuilder
    private func rowView(_ row: RoundRow) -> some View {
        switch row.kind {
        case .completed(let deltas, let cumulative):
            completedRow(roundNumber: row.roundNumber, deltas: deltas, cumulative: cumulative)
        case .current:
            currentRow(roundNumber: row.roundNumber)
        case .future:
            futureRow(roundNumber: row.roundNumber)
        }
    }

    /// Shared row scaffold: fixed round-number column (left-aligned, per the
    /// mockup) + flexible per-player columns whose content is centered at
    /// this scale, with the tint/corner-radius treatment `.current` needs
    /// and a hairline separator every row carries, matching `.gridrow` /
    /// `.gridrow.current` in the mockup.
    @ViewBuilder
    private func rowShell<Content: View>(
        roundNumber: Int,
        tinted: Bool,
        numberColor: Color,
        @ViewBuilder cells: () -> Content
    ) -> some View {
        HStack(spacing: 0) {
            Text("\(roundNumber)")
                .font(.system(size: rowNumberSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(numberColor)
                .frame(width: roundColumnWidth, alignment: .leading)
            cells()
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(tinted ? Color.feltGreen.opacity(0.12) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: tinted ? 8 : 0, style: .continuous))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(.separator).opacity(0.5)).frame(height: 0.5)
        }
    }

    /// A completed round: tappable (same plain-button pattern as
    /// `currentRow`) into `RoundEntryView` for that round, which renders
    /// its edit mode since the round's phase is already `.complete`.
    private func completedRow(roundNumber: Int, deltas: [Int?], cumulative: [Int]) -> some View {
        Button {
            selectedRoundNumber = roundNumber
        } label: {
            rowShell(roundNumber: roundNumber, tinted: false, numberColor: .secondary) {
                ForEach(participants.indices, id: \.self) { i in
                    VStack(alignment: .center, spacing: 1) {
                        if let delta = deltas[i] {
                            Text(ScoreFormat.delta(delta))
                                .font(.system(size: cellValueSize, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(delta >= 0 ? Color.feltGreen : Color.terracotta)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } else {
                            Text(verbatim: "\u{2014}")
                                .font(.system(size: cellValueSize, weight: .bold))
                                .foregroundStyle(Color(.tertiaryLabel))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Text(ScoreFormat.score(cumulative[i]))
                            .font(.system(size: cellCumulativeSize, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(completedSpoken(roundNumber: roundNumber, deltas: deltas, cumulative: cumulative))
        .accessibilityHint(String(localized: "Edits this round"))
    }

    /// "Round 3. Kelly: +40, total 90. Justin: ..." for the whole row.
    private func completedSpoken(roundNumber: Int, deltas: [Int?], cumulative: [Int]) -> String {
        var parts = [String(localized: "Round \(roundNumber)")]
        for (i, participant) in participants.enumerated() {
            let name = participant.displayNameSnapshot
            if let delta = deltas[i] {
                parts.append(String(localized: "\(name): \(ScoreFormat.delta(delta)), total \(ScoreFormat.score(cumulative[i]))"))
            } else {
                parts.append(String(localized: "\(name): no result"))
            }
        }
        return parts.joined(separator: ". ")
    }

    /// The in-progress round: felt-green tint, "—" placeholders, and the whole
    /// row is a tap target into `RoundEntryView` for `game.currentRoundNumber`.
    private func currentRow(roundNumber: Int) -> some View {
        Button {
            navigateToRoundEntry = true
        } label: {
            rowShell(roundNumber: roundNumber, tinted: true, numberColor: Color.feltGreen) {
                ForEach(participants.indices, id: \.self) { _ in
                    Text(verbatim: "\u{2014}")
                        .font(.system(size: cellValueSize, weight: .bold))
                        .foregroundStyle(Color(.tertiaryLabel))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Round \(roundNumber)") + ". " + String(localized: "In play"))
    }

    private func futureRow(roundNumber: Int) -> some View {
        rowShell(roundNumber: roundNumber, tinted: false, numberColor: .secondary) {
            ForEach(participants.indices, id: \.self) { _ in
                Text(verbatim: "\u{00B7}")
                    .font(.system(size: cellValueSize, weight: .bold))
                    .foregroundStyle(Color(.tertiaryLabel))
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .opacity(0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Round \(roundNumber)") + ". " + String(localized: "Not played yet"))
    }

    // MARK: - Pinned total row

    private var totalRow: some View {
        HStack(spacing: 0) {
            Text("Total")
                .font(.system(size: totalLabelSize, weight: .heavy))
                .foregroundStyle(.primary)
                .frame(width: roundColumnWidth, alignment: .leading)

            ForEach(Array(participants.enumerated()), id: \.offset) { index, _ in
                HStack(spacing: 4) {
                    Text(ScoreFormat.score(totals[index]))
                        .font(.system(size: totalScoreSize, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if leaderIndices.contains(index) {
                        Image(systemName: "star.fill")
                            .font(.system(size: totalStarSize))
                            .foregroundStyle(Color.brassGold)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(totalSpoken)
    }

    private var totalSpoken: String {
        let scores = participants.enumerated().map { index, participant in
            "\(participant.displayNameSnapshot) \(ScoreFormat.score(totals[index]))"
        }
        return ([String(localized: "Total")] + scores).joined(separator: ". ")
    }
}
