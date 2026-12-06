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
                forgeHeader

                if let statusBanner {
                    LiquidGlassCard(cornerRadius: ShmandelRadius.innerCard, highlighted: true) {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .foregroundColor(ShmandelColors.accent)
                                .accessibilityHidden(true)
                            Text(statusBanner)
                                .font(ShmandelTypography.body)
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                        }
                        .padding(14)
                    }
                }

                if let draft = store.activeDraft {
                    draftLockStatusCard(draft: draft)
                    draftFiltersCard(draft: draft)
                    candidatesSection(draft: draft)
                    lockCard(draft: draft)
                } else {
                    startDraftCard
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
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

    private var forgeHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Forge")
                    .font(ShmandelTypography.screenTitle)
                    .foregroundColor(ShmandelColors.onBackground)
                Text("Double-blind spot & quest resolver")
                    .font(.system(.caption, design: .default).weight(.medium))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }
            Spacer()
            if let draft = store.activeDraft {
                StatusBadgePill(
                    text: draft.fogOfWar ? "FOG ON" : "DRAFT",
                    icon: draft.fogOfWar ? "cloud.fog.fill" : "wand.and.stars"
                )
            }
        }
    }

    private var startDraftCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(ShmandelColors.accentSoft)
                            .frame(width: 44, height: 44)
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(ShmandelColors.accent)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Double-Blind Draft")
                            .font(ShmandelTypography.sectionTitle)
                            .foregroundColor(ShmandelColors.onBackground)
                        Text("Mutual taste without spoilers")
                            .font(.system(.caption, design: .default))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    ritualStep(num: "01", title: "Filter privately", desc: "Pick your budget, distance, and vibe.")
                    ritualStep(num: "02", title: "Vote in secret", desc: "Pass, Yes, or Super — hidden from your partner.")
                    ritualStep(num: "03", title: "Lock & match", desc: "Both lock in to reveal the overlapping Quest.")
                }

                EditorialDivider()

                Toggle(isOn: $fogOfWar) {
                    HStack(spacing: 10) {
                        Image(systemName: "cloud.fog.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(ShmandelColors.accent)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fog of War")
                                .font(ShmandelTypography.cardTitle)
                                .foregroundColor(ShmandelColors.onBackground)
                            Text("Hide future waypoints until GPS check-in")
                                .font(.system(.caption, design: .default))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }
                    }
                }
                .tint(ShmandelColors.accent)

                AccentPillButton(title: busy ? "Starting..." : "Start Draft Session", icon: "wand.and.stars", disabled: busy) {
                    Task { await startDraft() }
                }
            }
            .padding(20)
        }
    }

    private func ritualStep(num: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(num)
                .font(ShmandelTypography.monoStamp)
                .foregroundColor(ShmandelColors.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(ShmandelColors.accentSoft))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(.subheadline, design: .default).weight(.semibold))
                    .foregroundColor(ShmandelColors.onBackground)
                Text(desc)
                    .font(.system(.caption, design: .default))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }
        }
    }

    private func draftLockStatusCard(draft: DraftDTO) -> some View {
        LiquidGlassCard(cornerRadius: ShmandelRadius.innerCard, highlighted: draft.partnerLocked && !draft.myLocked) {
            HStack(spacing: 10) {
                lockParticipantChip(label: "You", locked: draft.myLocked)
                lockParticipantChip(label: "Partner", locked: draft.partnerLocked)
            }
            .padding(12)
        }
    }

    private func lockParticipantChip(label: String, locked: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: locked ? "lock.fill" : "clock")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(locked ? ShmandelColors.accent : ShmandelColors.onSurfaceMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(.caption2, design: .default).weight(.bold))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                Text(locked ? "Locked In" : "Voting")
                    .font(.system(.footnote, design: .default).weight(.semibold))
                    .foregroundColor(locked ? ShmandelColors.onBackground : ShmandelColors.onSurfaceMuted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ShmandelColors.surfaceVariant.opacity(locked ? 0.92 : 0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(locked ? ShmandelColors.accent.opacity(0.55) : ShmandelColors.borderSubtle, lineWidth: 0.85)
                )
        )
    }

    private func draftFiltersCard(draft: DraftDTO) -> some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    withAnimation(reduceMotion ? nil : ShmandelMotion.snappy) {
                        filtersExpanded.toggle()
                    }
                } label: {
                    HStack {
                        SectionEyebrow(title: "Private Filters", icon: "slider.horizontal.3")
                        Spacer()
                        Text("\(String(repeating: "$", count: maxBudget)) · \(Int(maxRadiusKm))km")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        Image(systemName: filtersExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(filtersExpanded ? "Collapse private filters" : "Expand private filters")

                if filtersExpanded {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Max Budget")
                            .font(.system(.caption, design: .default).weight(.semibold))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        HStack(spacing: 8) {
                            ForEach(1...4, id: \.self) { level in
                                let selected = maxBudget == level
                                Button {
                                    maxBudget = level
                                } label: {
                                    Text(String(repeating: "$", count: level))
                                        .font(.system(.footnote, design: .monospaced).weight(.bold))
                                        .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onBackground)
                                        .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                                        .background(
                                            Capsule()
                                                .fill(selected ? ShmandelColors.accent : ShmandelColors.surfaceVariant)
                                                .overlay(
                                                    Capsule().stroke(
                                                        selected ? ShmandelColors.accent : ShmandelColors.borderSubtle,
                                                        lineWidth: 0.85
                                                    )
                                                )
                                        )
                                }
                                .buttonStyle(ShmandelPressStyle())
                                .accessibilityLabel("Budget level \(level) of 4")
                                .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Search Radius")
                                .font(.system(.caption, design: .default).weight(.semibold))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                            Spacer()
                            Text("\(Int(maxRadiusKm)) km")
                                .font(ShmandelTypography.monoStamp)
                                .foregroundColor(ShmandelColors.accent)
                        }
                        Slider(value: $maxRadiusKm, in: 1...50, step: 1)
                            .tint(ShmandelColors.accent)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Environment")
                            .font(.system(.caption, design: .default).weight(.semibold))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        HStack(spacing: 6) {
                            envChip(value: nil, label: "Any", icon: "sparkles")
                            envChip(value: "INDOOR", label: "Indoor", icon: "house.fill")
                            envChip(value: "OUTDOOR", label: "Outdoor", icon: "leaf.fill")
                            envChip(value: "HYBRID", label: "Hybrid", icon: "circle.lefthalf.filled")
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Vibe (optional)")
                            .font(.system(.caption, design: .default).weight(.semibold))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        TextField("e.g. Cozy, Late-night, Quiet", text: $vibe)
                            .submitLabel(.done)
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(11)
                            .frame(minHeight: ShmandelSpacing.minTouchTarget)
                            .background(ShmandelColors.surfaceVariant)
                            .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous)
                                    .stroke(ShmandelColors.borderSubtle, lineWidth: 0.85)
                            )
                    }

                    GlassPillButton(title: busy ? "Filtering..." : "Apply Filters", icon: "slider.horizontal.3", disabled: busy) {
                        Task { await applyFilters(draftId: draft.id) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(18)
        }
    }

    private func envChip(value: String?, label: String, icon: String) -> some View {
        let selected = environment == value
        return Button {
            environment = value
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Text(label)
                    .font(.system(.caption2, design: .default).weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? ShmandelColors.accent : ShmandelColors.surfaceVariant.opacity(0.82))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selected ? ShmandelColors.accent : ShmandelColors.borderSubtle, lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(ShmandelPressStyle())
        .accessibilityLabel("\(label) environment")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func candidatesSection(draft: DraftDTO) -> some View {
        let votedCount = draft.candidates.filter { votes[$0.id] != nil }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionEyebrow(title: "Candidates", icon: "rectangle.stack.fill")
                Spacer()
                Text("\(votedCount)/\(draft.candidates.count) voted")
                    .font(ShmandelTypography.monoStamp)
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }

            if draft.candidates.isEmpty {
                LiquidGlassCard {
                    VStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 24))
                            .foregroundColor(ShmandelColors.accent)
                            .accessibilityHidden(true)
                        Text("No spots match current filters")
                            .font(ShmandelTypography.cardTitle)
                            .foregroundColor(ShmandelColors.onBackground)
                        Text("Widen your radius, raise budget, or clear vibe.")
                            .font(ShmandelTypography.body)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(draft.candidates) { spot in
                    let myVote = votes[spot.id]
                    LiquidGlassCard(cornerRadius: ShmandelRadius.innerCard, highlighted: myVote == "SUPER") {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(spot.category.uppercased())
                                        .font(ShmandelTypography.eyebrow)
                                        .tracking(1.1)
                                        .foregroundColor(ShmandelColors.accent)
                                    Text(spot.title)
                                        .font(ShmandelTypography.sectionTitle)
                                        .foregroundColor(ShmandelColors.onBackground)
                                }
                                Spacer()
                                Text(String(repeating: "$", count: max(1, min(4, spot.budget))))
                                    .font(ShmandelTypography.monoStamp)
                                    .foregroundColor(ShmandelColors.accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(ShmandelColors.accentSoft))
                            }

                            HStack(spacing: 6) {
                                spotTag(spot.environment)
                                spotTag(spot.vibe)
                            }

                            HStack(spacing: 8) {
                                voteButton(draftId: draft.id, spotId: spot.id, kind: "NO", label: "Pass", icon: "xmark", current: myVote)
                                voteButton(draftId: draft.id, spotId: spot.id, kind: "YES", label: "Yes", icon: "checkmark", current: myVote)
                                voteButton(draftId: draft.id, spotId: spot.id, kind: "SUPER", label: "Super", icon: "star.fill", current: myVote)
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
    }

    private func spotTag(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption2, design: .default).weight(.medium))
            .foregroundColor(ShmandelColors.onSurfaceMuted)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(ShmandelColors.surfaceVariant.opacity(0.85))
                    .overlay(Capsule().stroke(ShmandelColors.borderSubtle, lineWidth: 0.7))
            )
    }

    private func voteButton(draftId: String, spotId: String, kind: String, label: String, icon: String, current: String?) -> some View {
        let selected = current == kind
        let activeFill: Color = {
            switch kind {
            case "SUPER": return ShmandelColors.accent
            case "YES": return ShmandelColors.success
            default: return ShmandelColors.danger
            }
        }()
        let activeInk: Color = ShmandelColors.onAccent

        return Button {
            Task { await vote(draftId: draftId, spotId: spotId, kind: kind) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
                Text(label)
                    .font(.system(.footnote, design: .default).weight(.semibold))
            }
            .foregroundColor(selected ? activeInk : ShmandelColors.onBackground)
            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
            .background(
                Capsule()
                    .fill(selected ? activeFill : ShmandelColors.surfaceVariant)
                    .overlay(
                        Capsule().stroke(selected ? activeFill.opacity(0.8) : ShmandelColors.borderSubtle, lineWidth: 0.85)
                    )
            )
        }
        .buttonStyle(ShmandelPressStyle())
        .accessibilityLabel("\(label) vote")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func lockCard(draft: DraftDTO) -> some View {
        LiquidGlassCard(highlighted: draft.partnerLocked && !draft.myLocked) {
            VStack(alignment: .leading, spacing: 12) {
                Text(
                    draft.myLocked
                        ? "You are locked in"
                        : (draft.partnerLocked ? "Partner is waiting on you" : "Ready to lock your votes?")
                )
                .font(ShmandelTypography.sectionTitle)
                .foregroundColor(ShmandelColors.onBackground)

                Text(
                    draft.myLocked
                        ? "We'll unveil the matching Quest as soon as your partner locks in."
                        : (draft.partnerLocked
                            ? "Lock your selections now to reveal your shared Quest."
                            : "Your votes stay hidden until both of you lock in.")
                )
                .font(ShmandelTypography.body)
                .foregroundColor(ShmandelColors.onSurfaceMuted)

                AccentPillButton(
                    title: draft.myLocked ? "Locked In" : "Lock In Votes",
                    icon: "lock.fill",
                    disabled: draft.myLocked || busy
                ) {
                    Task { await lockDraft(draftId: draft.id) }
                }
            }
            .padding(18)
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
        let req = DraftFiltersRequest(
            maxBudget: maxBudget,
            maxRadiusKm: maxRadiusKm,
            originLat: coord?.latitude ?? 0,
            originLng: coord?.longitude ?? 0,
            environment: environment,
            vibe: vibe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : vibe.trimmingCharacters(in: .whitespacesAndNewlines)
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
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Active Quest")
                            .font(ShmandelTypography.screenTitle)
                            .foregroundColor(ShmandelColors.onBackground)
                        Text("Step \(min(quest.currentStep + 1, max(1, quest.waypoints.count))) of \(max(1, quest.waypoints.count)) · \(quest.status)")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.accent)
                    }
                    Spacer()
                    if quest.fogOfWar {
                        StatusBadgePill(text: "FOG", icon: "cloud.fog.fill")
                    }
                }

                LiquidGlassCard(highlighted: true) {
                    VStack(alignment: .leading, spacing: 14) {
                        questHorizontalTrack

                        Text(quest.title)
                            .font(.system(.title2, design: .serif).weight(.bold))
                            .foregroundColor(ShmandelColors.onBackground)

                        if let clue = activeWaypoint?.clue, !clue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("“\(clue)”")
                                .font(.system(.body, design: .serif).italic())
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(ShmandelColors.surfaceVariant.opacity(0.68))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(ShmandelColors.borderSubtle, lineWidth: 0.75)
                                        )
                                )
                        }

                        AccentPillButton(
                            title: checkingIn ? "Checking GPS..." : "GPS Check-In (<150m)",
                            icon: "location.fill",
                            disabled: checkingIn || quest.status == "COMPLETED"
                        ) {
                            Task { await performCheckin() }
                        }

                        GlassPillButton(title: "Snap Quest Polaroid", icon: "camera.fill") {
                            onSnapForQuest(quest.id)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(18)
                }

                if let feedback {
                    LiquidGlassCard(cornerRadius: ShmandelRadius.field, highlighted: true) {
                        HStack(spacing: 8) {
                            Image(systemName: "location.circle.fill")
                                .foregroundColor(ShmandelColors.accent)
                                .accessibilityHidden(true)
                            Text(feedback)
                                .font(ShmandelTypography.body)
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                        }
                        .padding(12)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(title: "Waypoints", icon: "map.fill")

                    ForEach(Array(quest.waypoints.enumerated()), id: \.element.id) { idx, wp in
                        waypointTimelineRow(wp: wp, isLast: idx == quest.waypoints.count - 1)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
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

    private var questHorizontalTrack: some View {
        let count = max(1, quest.waypoints.count)
        let current = max(0, min(quest.currentStep, count - 1))

        return HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { idx in
                let isDone = idx < current || quest.status == "COMPLETED"
                let isCurrent = idx == current && quest.status != "COMPLETED"
                ZStack {
                    if isCurrent {
                        Circle()
                            .stroke(ShmandelColors.accent.opacity(0.42), lineWidth: 2.5)
                            .frame(width: 20, height: 20)
                        Circle()
                            .fill(ShmandelColors.accent)
                            .frame(width: 10, height: 10)
                    } else if isDone {
                        Circle()
                            .fill(ShmandelColors.success)
                            .frame(width: 16, height: 16)
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .black))
                            .foregroundColor(ShmandelColors.onAccent)
                    } else {
                        Circle()
                            .fill(ShmandelColors.surfaceVariant)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(ShmandelColors.borderStrong, lineWidth: 0.8))
                    }
                }

                if idx < count - 1 {
                    Rectangle()
                        .fill(idx < current ? ShmandelColors.success.opacity(0.85) : ShmandelColors.borderSubtle)
                        .frame(height: 2)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func waypointTimelineRow(wp: WaypointDTO, isLast: Bool) -> some View {
        let isDone = wp.seq < quest.currentStep || quest.status == "COMPLETED"
        let isCurrent = wp.seq == quest.currentStep && quest.status != "COMPLETED"

        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(
                            isDone
                                ? ShmandelColors.success
                                : (isCurrent ? ShmandelColors.accent : ShmandelColors.surfaceVariant)
                        )
                        .frame(width: 30, height: 30)
                        .overlay(
                            Circle().stroke(
                                isCurrent ? ShmandelColors.accent.opacity(0.55) : ShmandelColors.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    Image(systemName: isDone ? "checkmark" : (isCurrent ? "mappin" : "lock.fill"))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(isDone || isCurrent ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                }
                .accessibilityHidden(true)

                if !isLast {
                    Rectangle()
                        .fill(isDone ? ShmandelColors.success.opacity(0.5) : ShmandelColors.borderSubtle)
                        .frame(width: 1.5)
                        .frame(maxHeight: .infinity)
                }
            }

            LiquidGlassCard(cornerRadius: ShmandelRadius.innerCard, highlighted: isCurrent) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("STOP \(wp.seq + 1)")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(isCurrent ? ShmandelColors.accent : ShmandelColors.onSurfaceMuted)
                        Spacer()
                        if isDone {
                            Text("DONE")
                                .font(.system(.caption2, design: .monospaced).weight(.bold))
                                .foregroundColor(ShmandelColors.success)
                        } else if isCurrent {
                            Text("ACTIVE")
                                .font(.system(.caption2, design: .monospaced).weight(.bold))
                                .foregroundColor(ShmandelColors.accent)
                        }
                    }

                    Text(wp.title)
                        .font(ShmandelTypography.cardTitle)
                        .foregroundColor(ShmandelColors.onBackground)

                    Text(wp.clue)
                        .font(isCurrent ? ShmandelTypography.editorialQuote : ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                .padding(14)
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
