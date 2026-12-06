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
    let api: ApiClient
    var maxHeight: CGFloat = 360
    var inScrollView: Bool = false
    var allowSwipe: Bool = true
    var interactiveReveal: Bool = false
    var externalRevealed: Bool = false
    @Binding var frontIndex: Int
    var onHoldRevealChanged: (Bool) -> Void = { _ in }
    var onTapCard: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ratio1: CGFloat = 0.85
    @State private var ratio2: CGFloat = 0.85
    @State private var dragX: CGFloat = 0
    @State private var tuckX: CGFloat = 0
    @State private var isFlipping = false
    @State private var isHorizontalDrag = false
    @State private var cardHoldRevealed = false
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
        let indicatorReserve: CGFloat = allowSwipe ? 48 : 0
        return max(140, maxHeight - 28 - indicatorReserve)
    }

    var body: some View {
        VStack(spacing: 10) {
            deckStage
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)
                .modifier(deckGestureModifier)

            if allowSwipe {
                Button {
                    commitFlip(direction: -1)
                } label: {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            ForEach(0..<2, id: \.self) { dotIdx in
                                let active = dotIdx == frontIndex
                                Capsule()
                                    .fill(
                                        active
                                            ? (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                            : Color.white.opacity(0.28)
                                    )
                                    .frame(width: active ? 18 : 6, height: 6)
                            }
                        }
                        .accessibilityHidden(true)

                        Text("Frame \(frontIndex + 1) of 2")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.onBackground)

                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(minHeight: ShmandelSpacing.minTouchTarget)
                    .background(
                        Capsule()
                            .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant).opacity(0.86))
                            .overlay(
                                Capsule().stroke(
                                    isSpicy ? ShmandelColors.spicyOutline : Color.white.opacity(0.16),
                                    lineWidth: 0.85
                                )
                            )
                    )
                }
                .buttonStyle(ShmandelPressStyle(scaleAmount: 0.96))
                .accessibilityLabel("Frame \(frontIndex + 1) of 2. Switch frame.")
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
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.82), value: activeRatio)
    }

    @ViewBuilder
    private func cardLayer(index: Int) -> some View {
        let isFront = index == frontIndex
        let fullFile = (index == 0) ? frame1Filename : frame2Filename
        let blurFile = (index == 0) ? frame1BlurFilename : frame2BlurFilename
        let dragProgress = min(1.0, abs(dragX) / 78.0)
        let restingTilt: Double = reduceMotion ? 0 : ((frontIndex == 0) ? 4.8 : -4.8)
        let restingX: CGFloat = (frontIndex == 0) ? 10 : -10
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        let rimColor: Color = {
            if isSpicy {
                return isFront ? ShmandelColors.spicyAccentGlow.opacity(0.65) : ShmandelColors.spicyOutline.opacity(0.85)
            }
            return isFront ? Color.white.opacity(0.32) : Color.white.opacity(0.14)
        }()

        ZStack {
            if !isSpicy {
                AuthenticatedImage(filename: fullFile, api: api) { ratio in
                    updateFullRatio(index: index, ratio: ratio, fullFile: fullFile, blurFile: blurFile)
                }
                if !isFront {
                    Color.black.opacity(0.28 * Double(1.0 - dragProgress))
                }
            } else if interactiveReveal {
                // Pre-load full photo underneath so hold-to-reveal is instantaneous.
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

                        Color(hex: 0x120308)
                            .opacity(isFront ? 0.66 : 0.80)
                            .overlay(
                                RadialGradient(
                                    colors: [ShmandelColors.spicyAccent.opacity(0.18), .clear],
                                    center: .center,
                                    startRadius: 12,
                                    endRadius: 180
                                )
                            )
                            .overlay(
                                Group {
                                    if isFront {
                                        VStack(spacing: 8) {
                                            ZStack {
                                                Circle()
                                                    .fill(ShmandelColors.spicySurfaceElevated.opacity(0.90))
                                                    .frame(width: 52, height: 52)
                                                    .overlay(
                                                        Circle().stroke(ShmandelColors.spicyAccentGlow.opacity(0.45), lineWidth: 1)
                                                    )
                                                Image(systemName: "flame.fill")
                                                    .font(.system(size: 22, weight: .semibold))
                                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                                            }
                                            Text("RED ROOM")
                                                .font(.system(.footnote, design: .serif).weight(.bold))
                                                .tracking(2.2)
                                                .foregroundColor(ShmandelColors.spicyOnAccent)
                                            Text("Hold card or button below")
                                                .font(.system(.caption, design: .default))
                                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                                        }
                                        .padding(16)
                                    }
                                }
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

                    Color(hex: 0x120308)
                        .opacity(isFront ? 0.56 : 0.74)
                        .overlay(
                            Group {
                                if isFront {
                                    VStack(spacing: 7) {
                                        ZStack {
                                            Circle()
                                                .fill(ShmandelColors.spicySurfaceElevated.opacity(0.88))
                                                .frame(width: 44, height: 44)
                                                .overlay(
                                                    Circle().stroke(ShmandelColors.spicyAccentGlow.opacity(0.45), lineWidth: 1)
                                                )
                                            Image(systemName: "flame.fill")
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                        }
                                        Text("RED ROOM")
                                            .font(.system(.caption, design: .serif).weight(.bold))
                                            .tracking(2.0)
                                            .foregroundColor(ShmandelColors.spicyOnAccent)
                                        Text("Tap to open & hold to reveal")
                                            .font(.system(.caption2, design: .default).weight(.medium))
                                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                                    }
                                    .padding(12)
                                }
                            }
                        )
                }
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(rimColor, lineWidth: isFront ? 1.1 : 0.85))
        .shadow(
            color: Color.black.opacity(isFront ? 0.50 : 0.28),
            radius: isFront ? 14 : 6,
            x: 0,
            y: isFront ? 7 : 3
        )
        .scaleEffect(isFront ? 1.0 : (0.94 + 0.06 * dragProgress))
        .rotationEffect(
            .degrees(
                isFront
                    ? (reduceMotion ? 0 : Double(max(-14, min(14, dragX / 18.0))))
                    : restingTilt * Double(1.0 - dragProgress)
            )
        )
        .offset(
            x: isFront ? dragX : (restingX * (1.0 - dragProgress) + tuckX),
            y: isFront ? (abs(dragX) * 0.05) : (5.0 * (1.0 - dragProgress))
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
            holdTask: $holdTask,
            onHoldRevealChanged: onHoldRevealChanged,
            onCommitFlip: { dir in commitFlip(direction: dir) }
        )
    }

    private func commitFlip(direction: CGFloat) {
        guard allowSwipe, !isFlipping else { return }
        if reduceMotion {
            dragX = 0
            tuckX = 0
            frontIndex = 1 - frontIndex
            return
        }
        isFlipping = true
        let toss: CGFloat = direction * 185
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
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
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
                                    holdTask = Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 120_000_000)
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
