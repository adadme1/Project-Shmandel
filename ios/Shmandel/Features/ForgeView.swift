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

    @State private var fogOfWar = false
    @State private var maxBudget = 3
    @State private var maxRadiusKm = 15.0
    @State private var environment: String? = nil
    @State private var vibe = ""
    @State private var votes: [String: String] = [:]
    @State private var statusBanner: String?
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Forge")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(ShmandelColors.onBackground)

                if let statusBanner {
                    LiquidGlassCard(cornerRadius: 16, highlighted: true) {
                        Text(statusBanner)
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(12)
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
            .padding(.bottom, 100)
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
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Double-Blind Draft")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(ShmandelColors.onBackground)
                Text("Both filter and vote in secret. Lock in to compute the intersection.")
                    .font(.system(size: 13))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                Toggle("Fog of War (hide future waypoints)", isOn: $fogOfWar)
                    .tint(ShmandelColors.accent)
                    .foregroundColor(ShmandelColors.onBackground)
                AccentPillButton(title: busy ? "Starting..." : "Start Draft Session", icon: "wand.and.stars", disabled: busy) {
                    Task { await startDraft() }
                }
            }
            .padding(18)
        }
    }

    private func draftFiltersCard(draft: DraftDTO) -> some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("FILTERS")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(ShmandelColors.accent)
                    Spacer()
                    Text(draft.status)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }

                Stepper("Max Budget: \(String(repeating: "$", count: maxBudget))", value: $maxBudget, in: 1...4)
                    .foregroundColor(ShmandelColors.onBackground)

                HStack {
                    Text("Radius: \(Int(maxRadiusKm)) km")
                        .font(.system(size: 14))
                        .foregroundColor(ShmandelColors.onBackground)
                    Slider(value: $maxRadiusKm, in: 1...50, step: 1)
                        .tint(ShmandelColors.accent)
                }

                Picker("Environment", selection: Binding(
                    get: { environment ?? "ANY" },
                    set: { environment = $0 == "ANY" ? nil : $0 }
                )) {
                    Text("Any").tag("ANY")
                    Text("Indoor").tag("INDOOR")
                    Text("Outdoor").tag("OUTDOOR")
                    Text("Hybrid").tag("HYBRID")
                }
                .pickerStyle(.segmented)

                GlassPillButton(title: "Apply Filters", icon: "slider.horizontal.3", disabled: busy) {
                    Task { await applyFilters(draftId: draft.id) }
                }
            }
            .padding(16)
        }
    }

    private func candidatesSection(draft: DraftDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CANDIDATES (\(draft.candidates.count))")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(ShmandelColors.onSurfaceMuted)

            ForEach(draft.candidates) { spot in
                let myVote = votes[spot.id]
                LiquidGlassCard(cornerRadius: 18, highlighted: myVote == "SUPER") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(spot.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                            Text(String(repeating: "$", count: max(1, min(4, spot.budget))))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(ShmandelColors.accent)
                        }
                        Text("\(spot.category) • \(spot.environment) • \(spot.vibe)")
                            .font(.system(size: 12))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)

                        HStack(spacing: 8) {
                            voteButton(draftId: draft.id, spotId: spot.id, kind: "NO", label: "Pass", current: myVote)
                            voteButton(draftId: draft.id, spotId: spot.id, kind: "YES", label: "Yes", current: myVote)
                            voteButton(draftId: draft.id, spotId: spot.id, kind: "SUPER", label: "Super", current: myVote)
                        }
                    }
                    .padding(14)
                }
            }
        }
    }

    private func voteButton(draftId: String, spotId: String, kind: String, label: String, current: String?) -> some View {
        let selected = current == kind
        return Button {
            Task { await vote(draftId: draftId, spotId: spotId, kind: kind) }
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onBackground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(selected ? ShmandelColors.accent : ShmandelColors.surfaceVariant)
                .clipShape(Capsule())
        }
    }

    private func lockCard(draft: DraftDTO) -> some View {
        LiquidGlassCard(highlighted: draft.partnerLocked && !draft.myLocked) {
            VStack(alignment: .leading, spacing: 10) {
                Text(
                    draft.myLocked
                        ? "You are locked in. Waiting for partner..."
                        : (draft.partnerLocked ? "Partner locked in! Lock yours to reveal match." : "Ready to lock in your votes?")
                )
                .font(.system(size: 14))
                .foregroundColor(ShmandelColors.onBackground)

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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Active Quest")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(ShmandelColors.onBackground)
                    Spacer()
                    if quest.fogOfWar {
                        Text("FOG")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(ShmandelColors.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(ShmandelColors.surfaceVariant)
                            .clipShape(Capsule())
                    }
                }

                LiquidGlassCard(highlighted: true) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(quest.title)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                        Text("Step \(min(quest.currentStep + 1, max(1, quest.waypoints.count))) of \(max(1, quest.waypoints.count)) • \(quest.status)")
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)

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
                    }
                    .padding(16)
                }

                if let feedback {
                    Text(feedback)
                        .font(.system(size: 13))
                        .foregroundColor(ShmandelColors.accent)
                }

                ForEach(quest.waypoints) { wp in
                    let isCurrent = wp.seq == quest.currentStep
                    let isDone = wp.seq < quest.currentStep
                    LiquidGlassCard(cornerRadius: 18, highlighted: isCurrent) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "mappin.circle.fill" : "lock.circle"))
                                .foregroundColor(isDone || isCurrent ? ShmandelColors.accent : ShmandelColors.onSurfaceMuted)
                                .font(.system(size: 20))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(wp.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ShmandelColors.onBackground)
                                Text(wp.clue)
                                    .font(.system(size: 13))
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                            }
                            Spacer()
                        }
                        .padding(14)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 100)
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
            feedback = updated.status == "COMPLETED" ? "Quest completed!" : "Checked in! Next waypoint unlocked."
            await store.syncWidgetSnapshot()
        } catch {
            feedback = error.localizedDescription
        }
    }
}
