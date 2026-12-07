import SwiftUI

struct AdaptiveAspectLayout: Layout {
    var aspectRatio: CGFloat
    var maxHeight: CGFloat

    var animatableData: CGFloat {
        get { aspectRatio }
        set { aspectRatio = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let availW = max(120, proposal.width ?? 320)
        let availH = max(120, min(proposal.height ?? maxHeight, maxHeight))
        let r = max(0.38, min(2.60, aspectRatio))
        let w = min(availW, availH * r)
        let h = w / r
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let childProposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        for subview in subviews {
            subview.place(at: center, anchor: .center, proposal: childProposal)
        }
    }
}

private enum DeckGestureMode {
    case undecided
    case swiping
    case holding
}

struct RelicCardDeck: View {
    let relicId: String
    let frame1Filename: String?
    let frame2Filename: String?
    var frame1BlurFilename: String? = nil
    var frame2BlurFilename: String? = nil
    var isSpicy: Bool = false
    var caption1: String? = nil
    var caption2: String? = nil
    var audio1Filename: String? = nil
    var audio1DurationMs: Int? = nil
    var audio2Filename: String? = nil
    var audio2DurationMs: Int? = nil
    var dateText: String? = nil
    var spotName: String? = nil
    let api: ApiClient
    var maxHeight: CGFloat = 380
    var inScrollView: Bool = false
    var allowSwipe: Bool = true
    var interactiveReveal: Bool = false
    var externalRevealed: Bool = false
    @Binding var frontIndex: Int
    var onHoldRevealChanged: (Bool) -> Void = { _ in }
    var onTapCard: (() -> Void)? = nil

    @State private var ratio1: CGFloat = 0.85
    @State private var ratio2: CGFloat = 0.85
    @State private var dragX: CGFloat = 0
    @State private var tuckX: CGFloat = 0
    @State private var isFlipping = false
    @State private var isHorizontalDrag = false
    @State private var cardHoldRevealed = false
    @State private var holdRingProgress: CGFloat = 0
    @State private var gestureMode: DeckGestureMode = .undecided
    @State private var holdTask: Task<Void, Never>?

    private var activeRatio: CGFloat {
        let raw = (frontIndex == 0) ? ratio1 : ratio2
        return max(0.38, min(2.60, raw))
    }

    private var effectiveRevealed: Bool {
        externalRevealed || cardHoldRevealed
    }

    private var deckHeight: CGFloat {
        let indicatorReserve: CGFloat = allowSwipe ? 52 : 0
        return max(150, maxHeight - 24 - indicatorReserve)
    }

    var body: some View {
        VStack(spacing: 12) {
            deckStage
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
                .modifier(deckGestureModifier)

            if allowSwipe {
                HStack(spacing: 14) {
                    Button {
                        commitFlip(direction: 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(ShmandelColors.champagneRose)
                            .frame(width: 44, height: 44)
                            .background(
                                Circle()
                                    .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated).opacity(0.92))
                            )
                            .overlay(
                                Circle()
                                    .stroke(
                                        (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose).opacity(0.45),
                                        lineWidth: 0.9
                                    )
                            )
                    }
                    .buttonStyle(ShmandelPressStyle())
                    .accessibilityLabel("Previous half")
                    .accessibilityHint("Flips between partner and your photo")

                    HStack(spacing: 8) {
                        ForEach(0..<2, id: \.self) { dotIdx in
                            let active = dotIdx == frontIndex
                            Capsule()
                                .fill(
                                    active
                                        ? (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accentGlow)
                                        : ShmandelColors.champagneRose.opacity(0.28)
                                )
                                .frame(width: active ? 18 : 6, height: 6)
                        }
                        Text(frontIndex == 0 ? "Half I" : "Half II")
                            .font(ShmandelTypography.filmDate)
                            .foregroundColor(ShmandelColors.champagneRose)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surface).opacity(0.88))
                            .overlay(
                                Capsule()
                                    .stroke(
                                        (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose).opacity(0.35),
                                        lineWidth: 0.8
                                    )
                            )
                    )

                    Button {
                        commitFlip(direction: -1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(ShmandelColors.champagneRose)
                            .frame(width: 44, height: 44)
                            .background(
                                Circle()
                                    .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated).opacity(0.92))
                            )
                            .overlay(
                                Circle()
                                    .stroke(
                                        (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose).opacity(0.45),
                                        lineWidth: 0.9
                                    )
                            )
                    }
                    .buttonStyle(ShmandelPressStyle())
                    .accessibilityLabel("Next half")
                    .accessibilityHint("Flips between partner and your photo")
                }
            }

            let activeAudioFilename = (frontIndex == 0) ? audio1Filename : audio2Filename
            let activeAudioDurationMs = (frontIndex == 0) ? audio1DurationMs : audio2DurationMs
            if let activeAudioFilename, !activeAudioFilename.isEmpty {
                VoiceNotePlayerPill(
                    playbackKey: "\(relicId)-half-\(frontIndex)",
                    audioFilename: activeAudioFilename,
                    durationMs: activeAudioDurationMs,
                    isSpicy: isSpicy,
                    revealed: !isSpicy || (interactiveReveal && effectiveRevealed),
                    api: api
                )
                .padding(.horizontal, 6)
            }
        }
        .onAppear {
            syncCachedRatios()
        }
        .onChange(of: relicId) { _ in
            resetStateForNewRelic()
        }
        .onDisappear {
            cancelHoldReveal()
        }
    }

    private var deckStage: some View {
        AdaptiveAspectLayout(aspectRatio: activeRatio, maxHeight: deckHeight) {
            ZStack {
                cardLayer(index: 0)
                    .zIndex(frontIndex == 0 ? 1 : 0)
                cardLayer(index: 1)
                    .zIndex(frontIndex == 1 ? 1 : 0)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: activeRatio)
    }

    @ViewBuilder
    private func cardLayer(index: Int) -> some View {
        let isFront = index == frontIndex
        let fullFile = (index == 0) ? frame1Filename : frame2Filename
        let blurFile = (index == 0) ? frame1BlurFilename : frame2BlurFilename
        let activeCaption = (index == 0 ? caption1 : caption2)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let dragProgress = min(1.0, abs(dragX) / 78.0)
        let restingTilt: Double = (frontIndex == 0) ? 4.8 : -4.8
        let restingX: CGFloat = (frontIndex == 0) ? 11 : -11
        let outerShape = RoundedRectangle(cornerRadius: ShmandelRadius.polaroid, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        let cardContent = ZStack {
            if !isSpicy {
                AuthenticatedImage(filename: fullFile, api: api) { ratio in
                    updateFullRatio(index: index, ratio: ratio, fullFile: fullFile, blurFile: blurFile)
                }
                if !isFront {
                    ShmandelColors.background.opacity(0.28 * Double(1.0 - dragProgress))
                }
            } else if interactiveReveal {
                AuthenticatedImage(filename: fullFile, api: api) { ratio in
                    updateFullRatio(index: index, ratio: ratio, fullFile: fullFile, blurFile: blurFile)
                }
                .opacity(isFront && effectiveRevealed ? 1 : 0)

                if !(isFront && effectiveRevealed) {
                    ZStack {
                        AuthenticatedImage(filename: blurFile, api: api) { ratio in
                            updateBlurRatio(index: index, ratio: ratio, fullFile: fullFile, blurFile: blurFile)
                        }
                        .blur(radius: 18)

                        RedRoomSilkVeilOverlay(
                            progress: isFront ? (effectiveRevealed ? 1.0 : holdRingProgress) : 0,
                            subtitle: "Hold to part the velvet",
                            compact: !isFront
                        )
                    }
                    .transition(.opacity)
                }
            } else {
                ZStack {
                    AuthenticatedImage(filename: blurFile, api: api) { ratio in
                        updateBlurRatio(index: index, ratio: ratio, fullFile: fullFile, blurFile: blurFile)
                    }
                    .blur(radius: 10)

                    RedRoomSilkVeilOverlay(
                        progress: 0,
                        subtitle: "After dark · Open to unveil",
                        compact: !isFront
                    )
                }
            }
        }

        VStack(alignment: .leading, spacing: caption1 == nil && caption2 == nil ? 0 : 8) {
            ZStack(alignment: .topTrailing) {
                cardContent
                    .clipShape(innerShape)
                    .overlay(
                        innerShape.stroke(
                            (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.satinPaperInk).opacity(0.16),
                            lineWidth: 0.75
                        )
                    )

                if isFront {
                    WaxSealBadge(
                        text: isSpicy ? "RED ROOM" : (index == 0 ? "I" : "II"),
                        icon: isSpicy ? "flame.fill" : "heart.fill",
                        spicy: isSpicy
                    )
                    .padding(8)
                }
            }

            if caption1 != nil || caption2 != nil {
                VStack(alignment: .leading, spacing: 3) {
                    if !activeCaption.isEmpty {
                        if isSpicy && !effectiveRevealed {
                            Text("Whisper sealed after dark...")
                                .font(ShmandelTypography.handwrittenCaption(14))
                                .foregroundColor(ShmandelColors.spicyTextMuted)
                                .lineLimit(1)
                        } else {
                            Text("“\(activeCaption)”")
                                .font(ShmandelTypography.handwrittenCaption(14))
                                .foregroundColor(isSpicy ? ShmandelColors.onBackground : ShmandelColors.satinPaperInk)
                                .lineLimit(2)
                        }
                    } else {
                        Text(isSpicy ? "Kept behind silk" : "Velvet keepsake")
                            .font(ShmandelTypography.handwrittenCaption(13))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.satinPaperMuted)
                    }

                    HStack(spacing: 6) {
                        if let spotName, !spotName.isEmpty, !isSpicy {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 9, weight: .semibold))
                            Text(spotName)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let dateText, !dateText.isEmpty {
                            Text(dateText)
                                .font(ShmandelTypography.filmDate)
                        }
                    }
                    .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.satinPaperMuted)
                }
                .padding(.horizontal, 3)
            }
        }
        .padding(9)
        .background(
            outerShape
                .fill(isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.satinPaper)
        )
        .overlay(
            outerShape
                .stroke(
                    isSpicy
                        ? (isFront ? ShmandelColors.spicyAccentGlow.opacity(0.72) : ShmandelColors.spicyOutline.opacity(0.85))
                        : (isFront ? ShmandelColors.champagneRose.opacity(0.85) : ShmandelColors.champagneRose.opacity(0.35)),
                    lineWidth: isFront ? 1.15 : 0.8
                )
        )
        .clipShape(outerShape)
        .shadow(
            color: (isSpicy ? ShmandelColors.spicyAccent : Color.black).opacity(isFront ? 0.42 : 0.24),
            radius: isFront ? 14 : 6,
            x: 0,
            y: isFront ? 7 : 3
        )
        .scaleEffect(isFront ? 1.0 : (0.93 + 0.07 * dragProgress))
        .rotationEffect(
            .degrees(
                isFront
                    ? Double(max(-15, min(15, dragX / 18.0)))
                    : restingTilt * Double(1.0 - dragProgress)
            )
        )
        .offset(
            x: isFront ? dragX : (restingX * (1.0 - dragProgress) + tuckX),
            y: isFront ? (abs(dragX) * 0.06) : (6.0 * (1.0 - dragProgress))
        )
    }

    private var deckGestureModifier: DeckGestureModifier {
        DeckGestureModifier(
            isSpicyInteractive: isSpicy && interactiveReveal,
            allowSwipe: allowSwipe,
            inScrollView: inScrollView,
            onTapCard: onTapCard,
            dragX: $dragX,
            isHorizontalDrag: $isHorizontalDrag,
            gestureMode: $gestureMode,
            cardHoldRevealed: $cardHoldRevealed,
            holdRingProgress: $holdRingProgress,
            holdTask: $holdTask,
            onHoldRevealChanged: onHoldRevealChanged,
            onCommitFlip: { dir in commitFlip(direction: dir) }
        )
    }

    private func commitFlip(direction: CGFloat) {
        guard allowSwipe, !isFlipping else { return }
        isFlipping = true
        let toss: CGFloat = direction * 190
        withAnimation(.easeOut(duration: 0.13)) {
            dragX = toss
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                tuckX = toss
                dragX = 0
                isFlipping = false
            }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.76)) {
                frontIndex = 1 - frontIndex
                tuckX = 0
            }
        }
    }

    private func syncCachedRatios() {
        if let r1 = RelicImageCache.aspectRatio(for: frame1Filename) ?? RelicImageCache.aspectRatio(for: frame1BlurFilename) {
            ratio1 = r1
        }
        if let r2 = RelicImageCache.aspectRatio(for: frame2Filename) ?? RelicImageCache.aspectRatio(for: frame2BlurFilename) {
            ratio2 = r2
        }
    }

    private func resetStateForNewRelic() {
        cancelHoldReveal()
        dragX = 0
        tuckX = 0
        isFlipping = false
        isHorizontalDrag = false
        ratio1 = 0.85
        ratio2 = 0.85
        syncCachedRatios()
    }

    private func cancelHoldReveal() {
        holdTask?.cancel()
        holdTask = nil
        gestureMode = .undecided
        holdRingProgress = 0
        if cardHoldRevealed {
            cardHoldRevealed = false
            onHoldRevealChanged(false)
        }
    }

    private func updateFullRatio(index: Int, ratio: CGFloat, fullFile: String?, blurFile: String?) {
        let clamped = max(0.38, min(2.60, ratio))
        if index == 0 { ratio1 = clamped } else { ratio2 = clamped }
        RelicImageCache.storeAspectRatio(clamped, for: fullFile)
        RelicImageCache.storeAspectRatio(clamped, for: blurFile)
    }

    private func updateBlurRatio(index: Int, ratio: CGFloat, fullFile: String?, blurFile: String?) {
        let clamped = max(0.38, min(2.60, ratio))
        if RelicImageCache.aspectRatio(for: fullFile) == nil {
            if index == 0 { ratio1 = clamped } else { ratio2 = clamped }
        }
        RelicImageCache.storeAspectRatio(clamped, for: blurFile)
    }
}

private struct DeckGestureModifier: ViewModifier {
    let isSpicyInteractive: Bool
    let allowSwipe: Bool
    let inScrollView: Bool
    let onTapCard: (() -> Void)?
    @Binding var dragX: CGFloat
    @Binding var isHorizontalDrag: Bool
    @Binding var gestureMode: DeckGestureMode
    @Binding var cardHoldRevealed: Bool
    @Binding var holdRingProgress: CGFloat
    @Binding var holdTask: Task<Void, Never>?
    let onHoldRevealChanged: (Bool) -> Void
    let onCommitFlip: (CGFloat) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isSpicyInteractive {
            content
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if gestureMode == .undecided {
                                if holdTask == nil {
                                    withAnimation(.linear(duration: 0.14)) {
                                        holdRingProgress = 1.0
                                    }
                                    holdTask = Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 140_000_000)
                                        guard !Task.isCancelled, gestureMode == .undecided else { return }
                                        gestureMode = .holding
                                        withAnimation(.easeOut(duration: 0.2)) {
                                            cardHoldRevealed = true
                                        }
                                        onHoldRevealChanged(true)
                                    }
                                }
                                let dx = value.translation.width
                                let dy = value.translation.height
                                if allowSwipe && abs(dx) > 12 && abs(dx) > abs(dy) * 1.15 {
                                    holdTask?.cancel()
                                    holdTask = nil
                                    holdRingProgress = 0
                                    gestureMode = .swiping
                                    dragX = max(-220, min(220, dx))
                                }
                            } else if gestureMode == .swiping {
                                dragX = max(-220, min(220, value.translation.width))
                            }
                        }
                        .onEnded { _ in
                            holdTask?.cancel()
                            holdTask = nil
                            holdRingProgress = 0
                            let endedMode = gestureMode
                            gestureMode = .undecided
                            if endedMode == .holding {
                                withAnimation(.easeOut(duration: 0.08)) {
                                    cardHoldRevealed = false
                                }
                                onHoldRevealChanged(false)
                            } else if endedMode == .swiping {
                                let finalX = dragX
                                if abs(finalX) >= 70 {
                                    onCommitFlip(finalX >= 0 ? 1 : -1)
                                } else {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                        dragX = 0
                                    }
                                }
                            } else if cardHoldRevealed {
                                withAnimation(.easeOut(duration: 0.08)) {
                                    cardHoldRevealed = false
                                }
                                onHoldRevealChanged(false)
                            }
                        }
                )
        } else if allowSwipe && inScrollView {
            content
                .contentShape(Rectangle())
                .onTapGesture {
                    onTapCard?()
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            if !isHorizontalDrag {
                                if abs(dx) > 14 && abs(dx) > abs(dy) * 1.35 {
                                    isHorizontalDrag = true
                                    dragX = max(-220, min(220, dx))
                                }
                            } else {
                                dragX = max(-220, min(220, dx))
                            }
                        }
                        .onEnded { _ in
                            if isHorizontalDrag {
                                isHorizontalDrag = false
                                let finalX = dragX
                                if abs(finalX) >= 70 {
                                    onCommitFlip(finalX >= 0 ? 1 : -1)
                                } else {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                        dragX = 0
                                    }
                                }
                            } else if dragX != 0 {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                    dragX = 0
                                }
                            }
                        }
                )
        } else if allowSwipe {
            content
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 10)
                        .onChanged { value in
                            dragX = max(-220, min(220, value.translation.width))
                        }
                        .onEnded { _ in
                            let finalX = dragX
                            if abs(finalX) >= 70 {
                                onCommitFlip(finalX >= 0 ? 1 : -1)
                            } else {
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                    dragX = 0
                                }
                            }
                        }
                )
        } else {
            content
                .contentShape(Rectangle())
                .onTapGesture {
                    onTapCard?()
                }
        }
    }
}
