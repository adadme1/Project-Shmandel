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

private enum RendezvousEnvironment: String, CaseIterable {
    case any = "ANY"
    case indoor = "INDOOR"
    case outdoor = "OUTDOOR"
    case hybrid = "HYBRID"

    var label: String {
        switch self {
        case .any: return "Any"
        case .indoor: return "Intimate"
        case .outdoor: return "Open Air"
        case .hybrid: return "Both"
        }
    }
}

private struct ResolverScreenView: View {
    @ObservedObject var store: ShmandelStore
    @Binding var preselectedSpotId: String?

    @State private var fogOfWar = false
    @State private var maxBudget = 3
    @State private var maxRadiusKm = 15.0
    @State private var environment: String? = nil
    @State private var vibe = ""
    @State private var votes: [String: String] = [:]
    @State private var statusBanner: String?
    @State private var busy = false

    private let suggestedVibes = ["Romantic", "Cozy", "After Dark", "Dimly Lit", "Rooftop"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionEyebrow(text: "Secret Rendezvous", icon: "sparkles", tint: ShmandelColors.champagneRose)
                    Text("Tonight")
                        .font(ShmandelTypography.scriptDisplay(36))
                        .foregroundColor(ShmandelColors.onBackground)
                }

                EditorialDivider(tint: ShmandelColors.champagneRose, symbol: "heart.fill")

                if let statusBanner {
                    LiquidGlassCard(cornerRadius: 18, highlighted: true) {
                        Text(statusBanner)
                            .font(ShmandelTypography.bodyMedium)
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if let draft = store.activeDraft {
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

    private var startDraftCard: some View {
        LiquidGlassCard(cornerRadius: 28, highlighted: true) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    WaxSealBadge(text: "DOUBLE-BLIND", icon: "lock.fill")
                    Spacer()
                    Image(systemName: "flame.fill")
                        .foregroundColor(ShmandelColors.accentGlow)
                }

                Text("Woven behind velvet")
                    .font(ShmandelTypography.editorialHeader(23))
                    .foregroundColor(ShmandelColors.onBackground)

                Text("Pick your mood, rate spots privately, and reveal tonight's itinerary only where your desires meet.")
                    .font(ShmandelTypography.bodyMedium)
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle(isOn: $fogOfWar) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mystery trail (Fog of War)")
                            .font(ShmandelTypography.bodyMedium)
                            .foregroundColor(ShmandelColors.onBackground)
                        Text("Keep future rendezvous stops veiled until you arrive")
                            .font(ShmandelTypography.caption)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }
                .tint(ShmandelColors.accent)

                AccentPillButton(
                    title: busy ? "Lighting Candles..." : "Spark Tonight",
                    icon: "sparkles",
                    disabled: busy
                ) {
                    Task { await startDraft() }
                }
            }
            .padding(20)
        }
    }

    private func draftFiltersCard(draft: DraftDTO) -> some View {
        LiquidGlassCard(cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionEyebrow(text: "Set the Mood", icon: "slider.horizontal.3")
                    Spacer()
                    StatusBadgePill(
                        text: draft.status,
                        foreground: ShmandelColors.champagneRose,
                        background: ShmandelColors.surfaceElevated,
                        border: ShmandelColors.champagneRose.opacity(0.4)
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Indulgence")
                        .font(ShmandelTypography.caption)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    HStack(spacing: 8) {
                        ForEach(1...4, id: \.self) { level in
                            let selected = maxBudget == level
                            Button {
                                maxBudget = level
                            } label: {
                                Text(String(repeating: "$", count: level))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(
                                        Capsule()
                                            .fill(selected ? ShmandelColors.accent : ShmandelColors.surfaceElevated)
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            selected ? ShmandelColors.champagneRose.opacity(0.6) : ShmandelColors.outline.opacity(0.6),
                                            lineWidth: 0.85
                                        )
                                    )
                            }
                            .buttonStyle(ShmandelPressStyle())
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Radius")
                            .font(ShmandelTypography.caption)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        Spacer()
                        Text("\(Int(maxRadiusKm)) km")
                            .font(ShmandelTypography.filmDate)
                            .foregroundColor(ShmandelColors.champagneRose)
                    }
                    Slider(value: $maxRadiusKm, in: 1...50, step: 1)
                        .tint(ShmandelColors.accentGlow)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Setting")
                        .font(ShmandelTypography.caption)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    HStack(spacing: 6) {
                        ForEach(RendezvousEnvironment.allCases, id: \.self) { envOpt in
                            let current = environment ?? "ANY"
                            let selected = current == envOpt.rawValue
                            Button {
                                environment = (envOpt == .any) ? nil : envOpt.rawValue
                            } label: {
                                Text(envOpt.label)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .background(
                                        Capsule()
                                            .fill(selected ? ShmandelColors.accent : ShmandelColors.surfaceElevated)
                                    )
                                    .overlay(
                                        Capsule().stroke(
                                            selected ? ShmandelColors.champagneRose.opacity(0.6) : ShmandelColors.outline.opacity(0.6),
                                            lineWidth: 0.8
                                        )
                                    )
                            }
                            .buttonStyle(ShmandelPressStyle())
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedVibes, id: \.self) { tag in
                            let selected = vibe.caseInsensitiveCompare(tag) == .orderedSame
                            Button {
                                vibe = selected ? "" : tag
                            } label: {
                                Text(tag)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.champagneRose)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(
                                        Capsule().fill(selected ? ShmandelColors.accent : ShmandelColors.surfaceElevated.opacity(0.8))
                                    )
                                    .overlay(
                                        Capsule().stroke(ShmandelColors.champagneRose.opacity(selected ? 0.7 : 0.25), lineWidth: 0.8)
                                    )
                            }
                            .buttonStyle(ShmandelPressStyle())
                        }
                    }
                }

                GlassPillButton(title: "Refine Invitations", icon: "sparkles", disabled: busy) {
                    Task { await applyFilters(draftId: draft.id) }
                }
            }
            .padding(16)
        }
    }

    private func candidatesSection(draft: DraftDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionEyebrow(
                text: "Secret Invitations (\(draft.candidates.count))",
                icon: "envelope.open.fill",
                tint: ShmandelColors.champagneRose
            )

            ForEach(draft.candidates) { spot in
                let myVote = votes[spot.id]
                LiquidGlassCard(cornerRadius: 22, highlighted: myVote == "SUPER") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(spot.title)
                                    .font(ShmandelTypography.editorialHeader(18))
                                    .foregroundColor(ShmandelColors.onBackground)
                                Text("\(spot.category) · \(spot.environment) · \(spot.vibe)")
                                    .font(ShmandelTypography.caption)
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                            }
                            Spacer()
                            StatusBadgePill(
                                text: String(repeating: "$", count: max(1, min(4, spot.budget))),
                                foreground: ShmandelColors.champagneRose,
                                background: ShmandelColors.surfaceElevated,
                                border: ShmandelColors.champagneRose.opacity(0.35)
                            )
                        }

                        HStack(spacing: 8) {
                            voteButton(
                                draftId: draft.id,
                                spotId: spot.id,
                                kind: "NO",
                                label: "Pass",
                                icon: "xmark",
                                current: myVote
                            )
                            voteButton(
                                draftId: draft.id,
                                spotId: spot.id,
                                kind: "YES",
                                label: "Tempted",
                                icon: "heart.fill",
                                current: myVote
                            )
                            voteButton(
                                draftId: draft.id,
                                spotId: spot.id,
                                kind: "SUPER",
                                label: "Crave",
                                icon: "flame.fill",
                                current: myVote
                            )
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func voteButton(
        draftId: String,
        spotId: String,
        kind: String,
        label: String,
        icon: String,
        current: String?
    ) -> some View {
        let selected = current == kind
        let isSuper = kind == "SUPER"
        let isPass = kind == "NO"
        return Button {
            Task { await vote(draftId: draftId, spotId: spotId, kind: kind) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(label)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundColor(
                selected
                    ? ShmandelColors.onAccent
                    : (isSuper ? ShmandelColors.champagneRose : ShmandelColors.onSurfaceMuted)
            )
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                Capsule()
                    .fill(
                        selected
                            ? (isPass
                                ? ShmandelColors.surfaceElevated
                                : (isSuper ? ShmandelColors.spicyAccent : ShmandelColors.accent))
                            : ShmandelColors.surfaceElevated.opacity(0.75)
                    )
            )
            .overlay(
                Capsule()
                    .stroke(
                        selected
                            ? ShmandelColors.champagneRose.opacity(0.65)
                            : ShmandelColors.outline.opacity(0.6),
                        lineWidth: 0.9
                    )
            )
        }
        .buttonStyle(ShmandelPressStyle())
    }

    private func lockCard(draft: DraftDTO) -> some View {
        LiquidGlassCard(cornerRadius: 24, highlighted: draft.partnerLocked && !draft.myLocked) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    WaxSealBadge(
                        text: draft.partnerLocked ? "PARTNER SEALED" : "DOUBLE-BLIND SEAL",
                        icon: "lock.fill",
                        spicy: draft.partnerLocked && !draft.myLocked
                    )
                    Spacer()
                }

                Text(
                    draft.myLocked
                        ? "Your desires are sealed. Waiting for your partner to lock in..."
                        : (draft.partnerLocked
                            ? "Your partner locked their choices! Seal yours now to reveal tonight's match."
                            : "Your votes stay completely secret until both of you lock in.")
                )
                .font(ShmandelTypography.bodyMedium)
                .foregroundColor(ShmandelColors.onBackground)

                AccentPillButton(
                    title: draft.myLocked ? "Desires Sealed" : "Seal My Desires",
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
            vibe: vibe.isEmpty ? nil : vibe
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
                statusBanner = "Sealed (\(res.status)). Waiting for partner."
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionEyebrow(text: "Active Rendezvous", icon: "heart.fill")
                        Text(quest.title)
                            .font(ShmandelTypography.scriptDisplay(30))
                            .foregroundColor(ShmandelColors.onBackground)
                    }
                    Spacer()
                    if quest.fogOfWar {
                        WaxSealBadge(text: "MYSTERY", icon: "eye.slash.fill")
                    }
                }

                LiquidGlassCard(cornerRadius: 26, highlighted: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Stop \(min(quest.currentStep + 1, max(1, quest.waypoints.count))) of \(max(1, quest.waypoints.count))")
                                .font(ShmandelTypography.editorialHeader(17))
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                            StatusBadgePill(
                                text: quest.status,
                                foreground: ShmandelColors.champagneRose,
                                background: ShmandelColors.surfaceElevated,
                                border: ShmandelColors.champagneRose.opacity(0.45)
                            )
                        }

                        AccentPillButton(
                            title: checkingIn ? "Checking Proximity..." : "Arrive & Check In (<150m)",
                            icon: "location.fill",
                            disabled: checkingIn || quest.status == "COMPLETED"
                        ) {
                            Task { await performCheckin() }
                        }

                        GlassPillButton(
                            title: "Capture Rendezvous Keepsake",
                            icon: "camera.aperture",
                            foreground: ShmandelColors.champagneRose
                        ) {
                            onSnapForQuest(quest.id)
                        }
                    }
                    .padding(18)
                }

                if let feedback {
                    Text(feedback)
                        .font(ShmandelTypography.bodyMedium)
                        .foregroundColor(ShmandelColors.champagneRose)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionEyebrow(text: "Candlelit Trail", icon: "mappin.and.ellipse")

                    ForEach(quest.waypoints) { wp in
                        let isCurrent = wp.seq == quest.currentStep
                        let isDone = wp.seq < quest.currentStep
                        LiquidGlassCard(cornerRadius: 20, highlighted: isCurrent) {
                            HStack(alignment: .top, spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            isCurrent
                                                ? ShmandelColors.accent
                                                : (isDone ? ShmandelColors.surfaceElevated : ShmandelColors.surfaceVariant)
                                        )
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle().stroke(
                                                (isCurrent || isDone)
                                                    ? ShmandelColors.champagneRose.opacity(0.75)
                                                    : ShmandelColors.outline,
                                                lineWidth: 1
                                            )
                                        )
                                    Image(systemName: isDone ? "checkmark" : (isCurrent ? "heart.fill" : "lock.fill"))
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(
                                            isCurrent
                                                ? ShmandelColors.onAccent
                                                : (isDone ? ShmandelColors.champagneRose : ShmandelColors.onSurfaceMuted)
                                        )
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(wp.title)
                                        .font(ShmandelTypography.editorialHeader(16))
                                        .foregroundColor(ShmandelColors.onBackground)
                                    Text(wp.clue)
                                        .font(ShmandelTypography.handwrittenCaption(14))
                                        .foregroundColor(
                                            isCurrent ? ShmandelColors.champagneRose : ShmandelColors.onSurfaceMuted
                                        )
                                }
                                Spacer()
                            }
                            .padding(14)
                        }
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

    private func performCheckin() async {
        checkingIn = true
        feedback = nil
        defer { checkingIn = false }
        do {
            let coord = try await store.location.requestOneShotLocation()
            let updated = try await store.api.checkinQuest(questId: quest.id, lat: coord.latitude, lng: coord.longitude)
            store.activeQuest = updated
            feedback = updated.status == "COMPLETED" ? "Rendezvous complete!" : "Checked in! Next secret unlocked."
            await store.syncWidgetSnapshot()
        } catch {
            feedback = error.localizedDescription
        }
    }
}
