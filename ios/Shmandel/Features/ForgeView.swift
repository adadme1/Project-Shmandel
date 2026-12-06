import SwiftUI
import WidgetKit

struct ForgeView: View {
    @ObservedObject var store: ShmandelStore
    @Binding var preselectedSpotId: String?
    let onSnapForQuest: (String) -> Void

    var body: some View {
        if let quest = store.activeQuest, preselectedSpotId == nil {
            QuestScreenView(quest: quest, store: store, onSnapForQuest: onSnapForQuest)
        } else {
            ResolverScreenView(store: store, preselectedSpotId: $preselectedSpotId)
        }
    }
}

private struct ResolverScreenView: View {
    @ObservedObject var store: ShmandelStore
    @Binding var preselectedSpotId: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fogOfWar = false
    @State private var maxBudget = 3
    @State private var maxRadiusKm = 15.0
    @State private var environment: String? = nil
    @State private var vibe = ""
    @State private var votes: [String: String] = [:]
    @State private var statusBanner: String?
    @State private var busy = false
    @State private var filtersExpanded = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                forgeMasthead

                if let statusBanner {
                    BauhausCard(fill: ShmandelColors.ochre) {
                        HStack(spacing: 10) {
                            BauhausStampBadge(
                                text: "NOTE",
                                foreground: ShmandelColors.paperCard,
                                background: ShmandelColors.ink
                            )
                            Text(statusBanner)
                                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                                .foregroundColor(ShmandelColors.ink)
                            Spacer()
                        }
                        .padding(12)
                    }
                }

                if let draft = store.activeDraft {
                    draftLockTicker(draft: draft)
                    draftFiltersCard(draft: draft)
                    candidatesSection(draft: draft)
                    lockCard(draft: draft)
                } else {
                    startDraftCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            if let pre = preselectedSpotId {
                votes[pre] = "SUPER"
            }
            if let d = store.activeDraft {
                ShmandelShared.markDraftSeen(id: d.id, status: d.status, partnerLocked: d.partnerLocked)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        .onChange(of: store.activeDraft?.partnerLocked) { _ in
            if let d = store.activeDraft {
                ShmandelShared.markDraftSeen(id: d.id, status: d.status, partnerLocked: d.partnerLocked)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    private var forgeMasthead: some View {
        VStack(alignment: .leading, spacing: 8) {
            BauhausRule(thickness: 3)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("FORGE")
                        .font(ShmandelTypography.masthead)
                        .foregroundColor(ShmandelColors.ink)
                    Text("DOUBLE-BLIND VENUE BALLOT")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                }
                Spacer()
                if let draft = store.activeDraft {
                    BauhausStampBadge(
                        text: draft.fogOfWar ? "FOG // ON" : "SESSION // LIVE",
                        icon: draft.fogOfWar ? "cloud.fog.fill" : "diamond.fill",
                        foreground: ShmandelColors.onOchre,
                        background: ShmandelColors.ochre
                    )
                } else {
                    BauhausTriadMark()
                }
            }
            BauhausRule(thickness: 1.5)
        }
    }

    private var startDraftCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Rectangle().fill(ShmandelColors.vermilion).frame(height: 10)
                    Rectangle().fill(ShmandelColors.cobalt).frame(height: 10)
                    Rectangle().fill(ShmandelColors.ochre).frame(height: 10)
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("SECRET INTERSECTION RITUAL")
                        .font(ShmandelTypography.headline)
                        .foregroundColor(ShmandelColors.ink)

                    HStack(alignment: .top, spacing: 8) {
                        ritualPillar(num: "01", title: "FILTER", desc: "Private limits")
                        ritualPillar(num: "02", title: "BALLOT", desc: "Secret votes")
                        ritualPillar(num: "03", title: "MATCH", desc: "Joint quest")
                    }

                    BauhausRule(thickness: 1.5)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FOG OF WAR")
                                .font(ShmandelTypography.monoValue)
                                .foregroundColor(ShmandelColors.ink)
                            Text("Hide future waypoints until GPS check-in")
                                .font(.system(.caption, design: .default))
                                .foregroundColor(ShmandelColors.inkMuted)
                        }
                        Spacer()
                        Toggle("", isOn: $fogOfWar)
                            .labelsHidden()
                            .tint(ShmandelColors.vermilion)
                            .accessibilityLabel("Fog of War mode")
                    }
                    .padding(12)
                    .background(ShmandelColors.ochre.opacity(fogOfWar ? 0.85 : 0.25))
                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.8))

                    AccentPillButton(title: busy ? "Starting..." : "Initiate Draft", icon: "diamond.fill", disabled: busy) {
                        Task { await startDraft() }
                    }
                }
                .padding(18)
            }
        }
    }

    private func ritualPillar(num: String, title: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(num)
                .font(ShmandelTypography.monoLabel)
                .foregroundColor(ShmandelColors.paperCard)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(ShmandelColors.ink)
            Text(title)
                .font(ShmandelTypography.monoValue)
                .foregroundColor(ShmandelColors.ink)
            Text(desc)
                .font(.system(.caption2, design: .default))
                .foregroundColor(ShmandelColors.inkMuted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShmandelColors.paper)
        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
    }

    private func draftLockTicker(draft: DraftDTO) -> some View {
        HStack(spacing: 10) {
            tickerCell(label: "YOU", locked: draft.myLocked, fill: ShmandelColors.cobalt, textOnFill: ShmandelColors.onCobalt)
            tickerCell(label: "PARTNER", locked: draft.partnerLocked, fill: ShmandelColors.ochre, textOnFill: ShmandelColors.onOchre)
        }
    }

    private func tickerCell(label: String, locked: Bool, fill: Color, textOnFill: Color) -> some View {
        BauhausCard(
            cornerRadius: ShmandelRadius.stamp,
            fill: locked ? fill : ShmandelColors.paperCard,
            shadowOffset: 3
        ) {
            HStack(spacing: 8) {
                Image(systemName: locked ? "lock.fill" : "clock")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(locked ? textOnFill : ShmandelColors.inkMuted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(label)
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundColor(locked ? textOnFill.opacity(0.85) : ShmandelColors.inkMuted)
                    Text(locked ? "LOCKED IN" : "VOTING")
                        .font(ShmandelTypography.monoValue)
                        .foregroundColor(locked ? textOnFill : ShmandelColors.ink)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private func draftFiltersCard(draft: DraftDTO) -> some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                        filtersExpanded.toggle()
                    }
                } label: {
                    HStack {
                        BauhausStampBadge(text: "PRIVATE FILTERS", icon: "slider.horizontal.3", background: ShmandelColors.cobalt)
                        Spacer()
                        Text("\(String(repeating: "$", count: maxBudget)) · \(Int(maxRadiusKm))KM")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.ink)
                        Image(systemName: filtersExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(ShmandelColors.ink)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if filtersExpanded {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MAX BUDGET")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.inkMuted)
                        HStack(spacing: 6) {
                            ForEach(1...4, id: \.self) { level in
                                let selected = maxBudget == level
                                Button {
                                    maxBudget = level
                                } label: {
                                    Text(String(repeating: "$", count: level))
                                        .font(ShmandelTypography.keycap)
                                        .foregroundColor(selected ? ShmandelColors.paperCard : ShmandelColors.ink)
                                        .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                                        .background(selected ? ShmandelColors.ink : ShmandelColors.paper)
                                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                                }
                                .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                                .accessibilityLabel("Budget level \(level) of 4")
                                .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("RADIUS")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.inkMuted)
                            Spacer()
                            Text("\(Int(maxRadiusKm)) KM")
                                .font(ShmandelTypography.monoValue)
                                .foregroundColor(ShmandelColors.vermilion)
                        }
                        Slider(value: $maxRadiusKm, in: 1...50, step: 1)
                            .tint(ShmandelColors.vermilion)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("ENVIRONMENT")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.inkMuted)
                        HStack(spacing: 6) {
                            envKeycap(value: nil, label: "ANY", icon: "sparkles")
                            envKeycap(value: "INDOOR", label: "IN", icon: "house.fill")
                            envKeycap(value: "OUTDOOR", label: "OUT", icon: "leaf.fill")
                            envKeycap(value: "HYBRID", label: "MIX", icon: "circle.lefthalf.filled")
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("VIBE (OPTIONAL)")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.inkMuted)
                        TextField("e.g. Cozy, Late-night", text: $vibe)
                            .submitLabel(.done)
                            .foregroundColor(ShmandelColors.ink)
                            .padding(11)
                            .frame(minHeight: ShmandelSpacing.minTouchTarget)
                            .background(ShmandelColors.paper)
                            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.8))
                    }

                    AccentPillButton(
                        title: busy ? "Filtering..." : "Apply Filters",
                        icon: "slider.horizontal.3",
                        disabled: busy,
                        fillColor: ShmandelColors.cobalt
                    ) {
                        Task { await applyFilters(draftId: draft.id) }
                    }
                }
            }
            .padding(16)
        }
    }

    private func envKeycap(value: String?, label: String, icon: String) -> some View {
        let selected = environment == value
        return Button {
            environment = value
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .accessibilityHidden(true)
                Text(label)
                    .font(ShmandelTypography.monoLabel)
                    .lineLimit(1)
            }
            .foregroundColor(selected ? ShmandelColors.paperCard : ShmandelColors.ink)
            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
            .background(selected ? ShmandelColors.ink : ShmandelColors.paper)
            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
        .accessibilityLabel("\(label) environment")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func candidatesSection(draft: DraftDTO) -> some View {
        let votedCount = draft.candidates.filter { votes[$0.id] != nil }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                BauhausStampBadge(text: "BALLOT TICKETS", icon: "rectangle.stack.fill", background: ShmandelColors.ink)
                Spacer()
                Text("\(votedCount)/\(draft.candidates.count) VOTED")
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(ShmandelColors.ink)
            }

            if draft.candidates.isEmpty {
                BauhausCard {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ShmandelColors.vermilion)
                            .accessibilityHidden(true)
                        Text("NO SPOTS MATCH FILTERS")
                            .font(ShmandelTypography.monoValue)
                            .foregroundColor(ShmandelColors.ink)
                        Text("Increase radius, raise budget, or clear vibe filter.")
                            .font(ShmandelTypography.body)
                            .foregroundColor(ShmandelColors.inkMuted)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(Array(draft.candidates.enumerated()), id: \.element.id) { idx, spot in
                    let myVote = votes[spot.id]
                    BauhausCard(borderColor: myVote == "SUPER" ? ShmandelColors.vermilion : ShmandelColors.ink) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(String(format: "#%02d", idx + 1))
                                            .font(ShmandelTypography.monoLabel)
                                            .foregroundColor(ShmandelColors.paperCard)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(ShmandelColors.ink)
                                        Text(spot.category.uppercased())
                                            .font(ShmandelTypography.monoLabel)
                                            .foregroundColor(ShmandelColors.vermilion)
                                    }
                                    Text(spot.title)
                                        .font(ShmandelTypography.headline)
                                        .foregroundColor(ShmandelColors.ink)
                                }
                                Spacer()
                                BauhausStampBadge(
                                    text: String(repeating: "$", count: max(1, min(4, spot.budget))),
                                    foreground: ShmandelColors.ink,
                                    background: ShmandelColors.ochre
                                )
                            }

                            HStack(spacing: 6) {
                                ticketTag(spot.environment)
                                ticketTag(spot.vibe)
                            }

                            // Perforated ticket stub divider
                            PerforatedDivider()

                            HStack(spacing: 8) {
                                voteKeycap(draftId: draft.id, spotId: spot.id, kind: "NO", label: "PASS", icon: "xmark", current: myVote)
                                voteKeycap(draftId: draft.id, spotId: spot.id, kind: "YES", label: "YES", icon: "checkmark", current: myVote)
                                voteKeycap(draftId: draft.id, spotId: spot.id, kind: "SUPER", label: "SUPER", icon: "star.fill", current: myVote)
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
    }

    private func ticketTag(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .monospaced).weight(.semibold))
            .foregroundColor(ShmandelColors.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(ShmandelColors.paperMuted)
            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.2))
    }

    private func voteKeycap(draftId: String, spotId: String, kind: String, label: String, icon: String, current: String?) -> some View {
        let selected = current == kind
        let activeFill: Color = {
            switch kind {
            case "SUPER": return ShmandelColors.ochre
            case "YES": return ShmandelColors.cobalt
            default: return ShmandelColors.ink
            }
        }()
        let activeFg: Color = (kind == "SUPER") ? ShmandelColors.onOchre : ShmandelColors.paperCard

        return Button {
            Task { await vote(draftId: draftId, spotId: spotId, kind: kind) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
                Text(label)
                    .font(ShmandelTypography.monoLabel)
            }
            .foregroundColor(selected ? activeFg : ShmandelColors.ink)
            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
            .background(selected ? activeFill : ShmandelColors.paper)
            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
            .background(
                Rectangle()
                    .fill(ShmandelColors.ink)
                    .offset(x: selected ? 1 : 2.5, y: selected ? 1 : 2.5)
            )
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
        .accessibilityLabel("\(label) vote")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func lockCard(draft: DraftDTO) -> some View {
        BauhausCard(fill: draft.partnerLocked && !draft.myLocked ? ShmandelColors.ochre : ShmandelColors.paperCard) {
            VStack(alignment: .leading, spacing: 12) {
                Text(
                    draft.myLocked
                        ? "BALLOT SEALED // AWAITING PARTNER"
                        : (draft.partnerLocked ? "PARTNER LOCKED // YOUR TURN" : "FINALIZE & LOCK BALLOT")
                )
                .font(ShmandelTypography.cardTitle)
                .foregroundColor(ShmandelColors.ink)

                Text(
                    draft.myLocked
                        ? "Votes locked. Match unlocks as soon as your partner confirms."
                        : "Mutual picks compute automatically once both partners lock in."
                )
                .font(ShmandelTypography.body)
                .foregroundColor(ShmandelColors.inkMuted)

                AccentPillButton(
                    title: draft.myLocked ? "Locked In" : "Lock In Votes",
                    icon: "lock.fill",
                    disabled: draft.myLocked || busy
                ) {
                    Task { await lockDraft(draftId: draft.id) }
                }
            }
            .padding(16)
        }
    }

    private func startDraft() async {
        busy = true
        defer { busy = false }
        do {
            store.activeDraft = try await store.api.startOrGetDraft(fogOfWar: fogOfWar)
            preselectedSpotId = nil
            await store.syncWidgetSnapshot()
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    private func applyFilters(draftId: String) async {
        busy = true
        defer { busy = false }
        let coord = try? await store.location.requestOneShotLocation()
        let trimmedVibe = vibe.trimmingCharacters(in: .whitespacesAndNewlines)
        let req = DraftFiltersRequest(
            maxBudget: maxBudget,
            maxRadiusKm: maxRadiusKm,
            originLat: coord?.latitude ?? 0,
            originLng: coord?.longitude ?? 0,
            environment: environment,
            vibe: trimmedVibe.isEmpty ? nil : trimmedVibe
        )
        do {
            let candidates = try await store.api.updateDraftFilters(draftId: draftId, filters: req)
            if let d = store.activeDraft {
                store.activeDraft = DraftDTO(
                    id: d.id, status: d.status, fogOfWar: d.fogOfWar,
                    myLocked: d.myLocked, partnerLocked: d.partnerLocked,
                    candidates: candidates, matchedQuestId: d.matchedQuestId
                )
            }
            await store.syncWidgetSnapshot()
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    private func vote(draftId: String, spotId: String, kind: String) async {
        do {
            try await store.api.voteDraft(draftId: draftId, spotId: spotId, vote: kind)
            votes[spotId] = kind
            ShmandelShared.recordVote(draftId: draftId, spotId: spotId)
            await store.syncWidgetSnapshot()
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    private func lockDraft(draftId: String) async {
        busy = true
        defer { busy = false }
        do {
            let res = try await store.api.lockDraft(draftId: draftId)
            if let q = res.quest {
                store.activeQuest = q
                store.activeDraft = nil
                preselectedSpotId = nil
                await store.syncAll()
            } else {
                statusBanner = "Locked in (\(res.status)). Waiting for partner."
                await store.syncAll()
            }
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}

private struct PerforatedDivider: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: 1))
                p.addLine(to: CGPoint(x: geo.size.width, y: 1))
            }
            .stroke(ShmandelColors.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

private struct QuestScreenView: View {
    let quest: QuestDTO
    @ObservedObject var store: ShmandelStore
    let onSnapForQuest: (String) -> Void

    @State private var checkingIn = false
    @State private var feedback: String?

    private var activeWaypoint: WaypointDTO? {
        quest.waypoints.first(where: { $0.seq == quest.currentStep })
            ?? (quest.waypoints.indices.contains(quest.currentStep) ? quest.waypoints[quest.currentStep] : nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    BauhausRule(thickness: 3)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("EXPEDITION")
                                .font(ShmandelTypography.masthead)
                                .foregroundColor(ShmandelColors.ink)
                            Text("STEP \(min(quest.currentStep + 1, max(1, quest.waypoints.count))) OF \(max(1, quest.waypoints.count)) · \(quest.status)")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.vermilion)
                        }
                        Spacer()
                        if quest.fogOfWar {
                            BauhausStampBadge(
                                text: "FOG",
                                icon: "cloud.fog.fill",
                                foreground: ShmandelColors.onOchre,
                                background: ShmandelColors.ochre
                            )
                        }
                    }
                    BauhausRule(thickness: 1.5)
                }

                BauhausCard {
                    VStack(alignment: .leading, spacing: 14) {
                        bauhausBlockTrack

                        Text(quest.title.uppercased())
                            .font(ShmandelTypography.headline)
                            .foregroundColor(ShmandelColors.ink)

                        if let clue = activeWaypoint?.clue, !clue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack(spacing: 0) {
                                Rectangle()
                                    .fill(ShmandelColors.vermilion)
                                    .frame(width: 5)
                                Text("“\(clue)”")
                                    .font(ShmandelTypography.quoteLarge)
                                    .foregroundColor(ShmandelColors.ink)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .background(ShmandelColors.paper)
                            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
                        }

                        AccentPillButton(
                            title: checkingIn ? "Checking GPS..." : "GPS Check-In (<150m)",
                            icon: "location.fill",
                            disabled: checkingIn || quest.status == "COMPLETED"
                        ) {
                            Task { await performCheckin() }
                        }

                        GlassPillButton(title: "Snap Quest Evidence", icon: "camera.fill") {
                            onSnapForQuest(quest.id)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(16)
                }

                if let feedback {
                    BauhausCard(fill: ShmandelColors.ochre) {
                        HStack(spacing: 8) {
                            BauhausStampBadge(text: "GPS", foreground: ShmandelColors.paperCard, background: ShmandelColors.ink)
                            Text(feedback)
                                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                                .foregroundColor(ShmandelColors.ink)
                            Spacer()
                        }
                        .padding(12)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    BauhausStampBadge(text: "WAYPOINT LEDGER", icon: "map.fill", background: ShmandelColors.cobalt)

                    ForEach(Array(quest.waypoints.enumerated()), id: \.element.id) { idx, wp in
                        waypointLedgerRow(wp: wp, isLast: idx == quest.waypoints.count - 1)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .onAppear {
            ShmandelShared.markQuestSeen(id: quest.id, step: quest.currentStep)
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: quest.currentStep) { step in
            ShmandelShared.markQuestSeen(id: quest.id, step: step)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private var bauhausBlockTrack: some View {
        let count = max(1, quest.waypoints.count)
        let current = max(0, min(quest.currentStep, count - 1))

        return HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { idx in
                let isDone = idx < current || quest.status == "COMPLETED"
                let isCurrent = idx == current && quest.status != "COMPLETED"
                Text(String(format: "%02d", idx + 1))
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(isDone ? ShmandelColors.onEmerald : (isCurrent ? ShmandelColors.onVermilion : ShmandelColors.ink))
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .background(isDone ? ShmandelColors.emerald : (isCurrent ? ShmandelColors.vermilion : ShmandelColors.paper))
                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
            }
        }
        .accessibilityHidden(true)
    }

    private func waypointLedgerRow(wp: WaypointDTO, isLast: Bool) -> some View {
        let isDone = wp.seq < quest.currentStep || quest.status == "COMPLETED"
        let isCurrent = wp.seq == quest.currentStep && quest.status != "COMPLETED"

        return HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 4) {
                ZStack {
                    Rectangle()
                        .fill(isDone ? ShmandelColors.emerald : (isCurrent ? ShmandelColors.vermilion : ShmandelColors.paperMuted))
                        .frame(width: 30, height: 30)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                    Image(systemName: isDone ? "checkmark" : (isCurrent ? "mappin" : "lock.fill"))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(isDone || isCurrent ? ShmandelColors.paperCard : ShmandelColors.ink)
                }
                .accessibilityHidden(true)

                if !isLast {
                    Rectangle()
                        .fill(ShmandelColors.ink)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }

            BauhausCard(
                fill: isCurrent ? ShmandelColors.paperCard : ShmandelColors.paper,
                borderColor: isCurrent ? ShmandelColors.vermilion : ShmandelColors.ink,
                shadowOffset: isCurrent ? 4 : 2
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("STOP \(String(format: "%02d", wp.seq + 1))")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(isCurrent ? ShmandelColors.vermilion : ShmandelColors.inkMuted)
                        Spacer()
                        if isDone {
                            BauhausStampBadge(text: "CLEARED", foreground: ShmandelColors.onEmerald, background: ShmandelColors.emerald)
                        } else if isCurrent {
                            BauhausStampBadge(text: "ACTIVE", foreground: ShmandelColors.onVermilion, background: ShmandelColors.vermilion)
                        }
                    }

                    Text(wp.title)
                        .font(ShmandelTypography.cardTitle)
                        .foregroundColor(ShmandelColors.ink)

                    Text(wp.clue)
                        .font(isCurrent ? ShmandelTypography.quote : ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.inkMuted)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func performCheckin() async {
        checkingIn = true
        feedback = nil
        defer { checkingIn = false }
        do {
            let coord = try await store.location.requestOneShotLocation()
            let updated = try await store.api.checkinQuest(questId: quest.id, lat: coord.latitude, lng: coord.longitude)
            store.activeQuest = updated
            feedback = updated.status == "COMPLETED" ? "Quest completed!" : "Checked in! Next waypoint unlocked."
            await store.syncWidgetSnapshot()
        } catch {
            feedback = error.localizedDescription
        }
    }
}
