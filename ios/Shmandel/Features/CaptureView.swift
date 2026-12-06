import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

private func prepareUploadImage(_ image: UIImage, mirrorHorizontally: Bool = false, maxDimension: CGFloat = 1440) -> UIImage {
    let origSize = image.size
    let maxSide = max(origSize.width, origSize.height)
    let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
    let targetSize = CGSize(
        width: max(1, (origSize.width * scale).rounded()),
        height: max(1, (origSize.height * scale).rounded())
    )

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
    return renderer.image { ctx in
        if mirrorHorizontally {
            ctx.cgContext.translateBy(x: targetSize.width, y: 0)
            ctx.cgContext.scaleBy(x: -1, y: 1)
        }
        image.draw(in: CGRect(origin: .zero, size: targetSize))
    }
}

final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.shmandel.camera")

    @Published var position: AVCaptureDevice.Position = .back
    @Published var flashMode: AVCaptureDevice.FlashMode = .auto
    @Published var isCapturing = false
    @Published var permissionDenied = false

    private var onCaptured: ((UIImage) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.configureAndRun()
                } else {
                    DispatchQueue.main.async { self.permissionDenied = true }
                }
            }
        default:
            DispatchQueue.main.async { self.permissionDenied = true }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func flipCamera() {
        let next: AVCaptureDevice.Position = (position == .back) ? .front : .back
        DispatchQueue.main.async { self.position = next }
        sessionQueue.async {
            self.reconfigureInput(position: next)
        }
    }

    func cycleFlash() {
        let next: AVCaptureDevice.FlashMode
        switch flashMode {
        case .auto: next = .on
        case .on: next = .off
        default: next = .auto
        }
        DispatchQueue.main.async { self.flashMode = next }
    }

    func capturePhoto(completion: @escaping (UIImage) -> Void) {
        guard !isCapturing else { return }
        DispatchQueue.main.async { self.isCapturing = true }
        self.onCaptured = completion

        let currentPos = self.position
        let currentFlash = self.flashMode

        sessionQueue.async {
            if let conn = self.photoOutput.connection(with: .video) {
                if conn.isVideoOrientationSupported {
                    conn.videoOrientation = .portrait
                }
                if conn.isVideoMirroringSupported {
                    conn.isVideoMirrored = (currentPos == .front)
                }
            }
            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(currentFlash) && currentPos == .back {
                settings.flashMode = currentFlash
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func configureAndRun() {
        sessionQueue.async {
            if self.session.inputs.isEmpty {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo
                if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: self.position),
                   let input = try? AVCaptureDeviceInput(device: device),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                }
                self.session.commitConfiguration()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func reconfigureInput(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        for input in session.inputs {
            session.removeInput(input)
        }
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        session.commitConfiguration()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        defer {
            DispatchQueue.main.async { self.isCapturing = false }
        }
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let raw = UIImage(data: data) else { return }

        let processed = prepareUploadImage(raw, mirrorHorizontally: false, maxDimension: 1440)
        DispatchQueue.main.async {
            self.onCaptured?(processed)
            self.onCaptured = nil
        }
    }
}

private final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

struct NativeCameraView: View {
    let onCaptured: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = CameraController()
    @State private var showGrid = true

    private var flashIcon: String {
        switch controller.flashMode {
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        default: return "bolt.badge.a.fill"
        }
    }

    private var flashLabel: String {
        switch controller.flashMode {
        case .on: return "ON"
        case .off: return "OFF"
        default: return "AUTO"
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if controller.permissionDenied {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 38))
                        .foregroundColor(ShmandelColors.ochre)
                        .accessibilityHidden(true)
                    Text("CAMERA PERMISSION DISABLED")
                        .font(ShmandelTypography.monoValue)
                        .foregroundColor(.white)
                    GlassPillButton(title: "Close") { dismiss() }
                }
                .padding(24)
            } else {
                CameraPreviewRepresentable(session: controller.session)
                    .ignoresSafeArea()

                if showGrid {
                    RangefinderOpticalReticle()
                        .ignoresSafeArea()
                }

                VStack {
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                .background(ShmandelColors.ink.opacity(0.85))
                                .overlay(Rectangle().stroke(Color.white.opacity(0.55), lineWidth: 1.5))
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        .accessibilityLabel("Close camera")

                        Spacer()

                        Text("35MM // DUAL")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.ochre)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(ShmandelColors.ink.opacity(0.85))
                            .overlay(Rectangle().stroke(ShmandelColors.ochre.opacity(0.6), lineWidth: 1.2))

                        Spacer()

                        Button {
                            showGrid.toggle()
                        } label: {
                            Image(systemName: "grid")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(showGrid ? ShmandelColors.ochre : .white)
                                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                .background(ShmandelColors.ink.opacity(0.85))
                                .overlay(
                                    Rectangle().stroke(
                                        showGrid ? ShmandelColors.ochre : Color.white.opacity(0.45),
                                        lineWidth: 1.5
                                    )
                                )
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        .accessibilityLabel(showGrid ? "Hide viewfinder reticle" : "Show viewfinder reticle")

                        if controller.position == .back {
                            Button {
                                controller.cycleFlash()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: flashIcon)
                                        .font(.system(size: 13, weight: .bold))
                                        .accessibilityHidden(true)
                                    Text(flashLabel)
                                        .font(ShmandelTypography.monoLabel)
                                }
                                .foregroundColor(controller.flashMode == .on ? ShmandelColors.ochre : .white)
                                .padding(.horizontal, 10)
                                .frame(minHeight: ShmandelSpacing.minTouchTarget)
                                .background(ShmandelColors.ink.opacity(0.85))
                                .overlay(
                                    Rectangle().stroke(
                                        controller.flashMode == .on ? ShmandelColors.ochre : Color.white.opacity(0.45),
                                        lineWidth: 1.5
                                    )
                                )
                            }
                            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                            .accessibilityLabel("Flash mode \(flashLabel)")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)

                    Spacer()

                    HStack {
                        Color.clear.frame(width: 50, height: 50)

                        Spacer()

                        // Physical Bauhaus Signal-Vermilion Shutter Release
                        Button {
                            controller.capturePhoto { image in
                                onCaptured(image)
                                dismiss()
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(ShmandelColors.paperCard)
                                    .frame(width: 78, height: 78)
                                    .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 2.5))
                                Circle()
                                    .fill(controller.isCapturing ? ShmandelColors.ochre : ShmandelColors.vermilion)
                                    .frame(width: 58, height: 58)
                                    .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 2))
                            }
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 2))
                        .disabled(controller.isCapturing)
                        .accessibilityLabel("Release camera shutter")

                        Spacer()

                        Button {
                            controller.flipCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 50, height: 50)
                                .background(ShmandelColors.ink.opacity(0.85))
                                .overlay(Rectangle().stroke(Color.white.opacity(0.55), lineWidth: 1.5))
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        .accessibilityLabel("Flip camera")
                    }
                    .padding(.horizontal, 26)
                    .padding(.bottom, 32)
                }
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .statusBarHidden(true)
    }
}

private struct RangefinderOpticalReticle: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cx = w * 0.5
            let cy = h * 0.5
            let boxW = w * 0.72
            let boxH = h * 0.56
            let left = cx - boxW * 0.5
            let right = cx + boxW * 0.5
            let top = cy - boxH * 0.5
            let bottom = cy + boxH * 0.5
            let arm: CGFloat = 20

            Path { p in
                // Rule of thirds lines
                p.move(to: CGPoint(x: w / 3, y: 0))
                p.addLine(to: CGPoint(x: w / 3, y: h))
                p.move(to: CGPoint(x: 2 * w / 3, y: 0))
                p.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                p.move(to: CGPoint(x: 0, y: h / 3))
                p.addLine(to: CGPoint(x: w, y: h / 3))
                p.move(to: CGPoint(x: 0, y: 2 * h / 3))
                p.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.16), lineWidth: 0.7)

            Path { p in
                // Rangefinder frame corners
                p.move(to: CGPoint(x: left, y: top + arm))
                p.addLine(to: CGPoint(x: left, y: top))
                p.addLine(to: CGPoint(x: left + arm, y: top))

                p.move(to: CGPoint(x: right - arm, y: top))
                p.addLine(to: CGPoint(x: right, y: top))
                p.addLine(to: CGPoint(x: right, y: top + arm))

                p.move(to: CGPoint(x: left, y: bottom - arm))
                p.addLine(to: CGPoint(x: left, y: bottom))
                p.addLine(to: CGPoint(x: left + arm, y: bottom))

                p.move(to: CGPoint(x: right - arm, y: bottom))
                p.addLine(to: CGPoint(x: right, y: bottom))
                p.addLine(to: CGPoint(x: right, y: bottom - arm))

                // Center focus cross
                p.move(to: CGPoint(x: cx - 10, y: cy))
                p.addLine(to: CGPoint(x: cx + 10, y: cy))
                p.move(to: CGPoint(x: cx, y: cy - 10))
                p.addLine(to: CGPoint(x: cx, y: cy + 10))
            }
            .stroke(ShmandelColors.ochre.opacity(0.75), lineWidth: 1.4)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CaptureView: View {
    @ObservedObject var store: ShmandelStore
    let relicId: String?
    let questId: String?
    var initialSource: String? = nil
    var lockedSpicy: Bool = false
    var onSpicyChanged: (Bool) -> Void = { _ in }
    let onDone: () -> Void
    let onCancel: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var capturedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var caption = ""
    @State private var attachLocation = true
    @State private var isSpicy = false
    @State private var uploading = false
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var didAutoOpen = false
    @FocusState private var captionFocused: Bool

    private var effectiveLockedSpicy: Bool {
        lockedSpicy || (relicId.flatMap { id in store.relics.first(where: { $0.id == id })?.spicy } ?? false)
    }

    private var spicyBinding: Binding<Bool> {
        Binding(
            get: { isSpicy },
            set: { next in
                guard !effectiveLockedSpicy else { return }
                withAnimation(reduceMotion ? nil : ShmandelMotion.crisp) {
                    isSpicy = next
                    if next {
                        attachLocation = false
                    }
                }
                if next {
                    RedRoomHaptics.shared.playTogglePulse()
                }
                onSpicyChanged(next)
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if isSpicy {
                    RedRoomBackdrop()
                } else {
                    BauhausPaperBackdrop()
                }

                ScrollView {
                    VStack(spacing: 16) {
                        filmStageCard

                        SafelightSwitchCard(
                            isSpicy: spicyBinding,
                            lockedSpicy: effectiveLockedSpicy,
                            disabled: uploading
                        )

                        noteAndLocationCard

                        if let errorText {
                            CaptureAdaptiveCard(isSpicy: isSpicy) {
                                HStack(spacing: 8) {
                                    BauhausStampBadge(
                                        text: "ERR",
                                        foreground: ShmandelColors.onVermilion,
                                        background: ShmandelColors.vermilion,
                                        borderColor: isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink
                                    )
                                    Text(errorText)
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                                    Spacer()
                                }
                                .padding(12)
                            }
                        }

                        submitButton
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onTapGesture {
                    captionFocused = false
                }
            }
            .animation(reduceMotion ? nil : ShmandelMotion.crisp, value: isSpicy)
            .navigationTitle(isSpicy ? "SAFELIGHT DARKROOM" : "FILM BENCH")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("CANCEL") {
                        captionFocused = false
                        onCancel()
                    }
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("DONE") { captionFocused = false }
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.vermilion)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                NativeCameraView { image in
                    capturedImage = image
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
            .onAppear {
                syncLockedSpicyIfNeeded()
                guard !didAutoOpen, capturedImage == nil, let initialSource else { return }
                didAutoOpen = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    if initialSource == "camera" {
                        showCamera = true
                    } else if initialSource == "library" {
                        showPhotoPicker = true
                    }
                }
            }
            .onChange(of: store.relics) { _ in
                syncLockedSpicyIfNeeded()
            }
            .onChange(of: selectedPhotoItem) { newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let raw = UIImage(data: data) {
                        let resized = await Task.detached(priority: .userInitiated) {
                            prepareUploadImage(raw, mirrorHorizontally: false)
                        }.value
                        await MainActor.run {
                            capturedImage = resized
                        }
                    }
                }
            }
        }
        .preferredColorScheme(isSpicy ? .dark : .light)
        .overlay {
            if isSpicy && scenePhase != .active {
                RedRoomPrivacyVeil()
            }
        }
    }

    private var filmStageCard: some View {
        let borderCol = isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let railBg = isSpicy ? ShmandelColors.spicyAccentDeep : ShmandelColors.ink
        let railHole = isSpicy ? ShmandelColors.spicyBackground : ShmandelColors.paper

        return CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(spacing: 0) {
                FilmSprocketRail(background: railBg, holeColor: railHole)

                VStack(spacing: 14) {
                    if let img = capturedImage {
                        ZStack(alignment: .topTrailing) {
                            AdaptiveAspectLayout(
                                aspectRatio: RelicImageCache.clampedRatio(for: img),
                                maxHeight: 400
                            ) {
                                GeometryReader { geo in
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: geo.size.width, height: geo.size.height)
                                        .clipped()
                                }
                            }
                            .overlay(Rectangle().stroke(borderCol, lineWidth: 2))

                            Button {
                                capturedImage = prepareUploadImage(img, mirrorHorizontally: true, maxDimension: 1440)
                            } label: {
                                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                    .background(ShmandelColors.ink.opacity(0.88))
                                    .overlay(Rectangle().stroke(Color.white.opacity(0.6), lineWidth: 1.5))
                            }
                            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                            .padding(8)
                            .accessibilityLabel("Mirror photo horizontally")
                        }
                    } else {
                        ZStack {
                            (isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paper)
                            VStack(spacing: 10) {
                                ZStack {
                                    Rectangle()
                                        .fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.ochre)
                                        .frame(width: 56, height: 56)
                                        .overlay(Rectangle().stroke(borderCol, lineWidth: 2))
                                    Image(systemName: isSpicy ? "flame.fill" : "camera.aperture")
                                        .font(.system(size: 26, weight: .bold))
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                                }
                                .accessibilityHidden(true)

                                Text(
                                    relicId != nil
                                        ? (isSpicy ? "PAIR SAFELIGHT PRINT" : "PAIR PARTNER EXPOSURE")
                                        : (isSpicy ? "NEW SAFELIGHT ROLL" : "NEW DUAL EXPOSURE")
                                )
                                .font(ShmandelTypography.headline)
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)

                                Text(
                                    relicId != nil
                                        ? "Double-blind: partner's print unveils once yours uploads."
                                        : "Shoot 35mm frame or import from your roll."
                                )
                                .font(ShmandelTypography.body)
                                .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
                                .multilineTextAlignment(.center)
                            }
                            .padding(20)
                        }
                        .frame(minHeight: 215)
                        .overlay(Rectangle().stroke(borderCol, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                    }

                    HStack(spacing: 10) {
                        Button {
                            captionFocused = false
                            showCamera = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .accessibilityHidden(true)
                                Text(capturedImage == nil ? "CAMERA" : "RETAKE")
                                    .font(ShmandelTypography.keycap)
                            }
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                            .background(isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperCard)
                            .overlay(Rectangle().stroke(borderCol, lineWidth: 2))
                            .background(
                                Rectangle()
                                    .fill(isSpicy ? ShmandelColors.spicyAccentDeep : ShmandelColors.ink)
                                    .offset(x: 3, y: 3)
                            )
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 2))

                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle")
                                    .font(.system(size: 13, weight: .bold))
                                    .accessibilityHidden(true)
                                Text("LIBRARY")
                                    .font(ShmandelTypography.keycap)
                            }
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onCobalt)
                            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                            .background(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.cobalt)
                            .overlay(Rectangle().stroke(borderCol, lineWidth: 2))
                            .background(
                                Rectangle()
                                    .fill(isSpicy ? ShmandelColors.spicyAccentDeep : ShmandelColors.ink)
                                    .offset(x: 3, y: 3)
                            )
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 2))
                    }
                }
                .padding(16)

                FilmSprocketRail(background: railBg, holeColor: railHole)
            }
        }
    }

    private var noteAndLocationCard: some View {
        let borderCol = isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let textCol = isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink
        let mutedCol = isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted
        let fieldBg = isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paper

        return CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("CAPTION // PULL QUOTE")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(mutedCol)

                    TextField("Write memory note...", text: $caption)
                        .focused($captionFocused)
                        .submitLabel(.done)
                        .onSubmit { captionFocused = false }
                        .foregroundColor(textCol)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(fieldBg)
                        .overlay(
                            Rectangle().stroke(
                                captionFocused
                                    ? (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.vermilion)
                                    : borderCol,
                                lineWidth: captionFocused ? 2.5 : 1.8
                            )
                        )
                }

                BauhausRule(color: borderCol, thickness: 1.5)

                if isSpicy {
                    HStack(spacing: 8) {
                        Image(systemName: "location.slash.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(ShmandelColors.spicyAccentGlow)
                            .accessibilityHidden(true)
                        Text("GPS STRIPPED IN SAFELIGHT MODE")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.spicyTextMuted)
                    }
                    .frame(minHeight: 32)
                } else {
                    Toggle(isOn: $attachLocation) {
                        HStack(spacing: 8) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(ShmandelColors.cobalt)
                                .accessibilityHidden(true)
                            Text("Pin coordinates on Atlas map")
                                .font(ShmandelTypography.body)
                                .foregroundColor(ShmandelColors.ink)
                        }
                    }
                    .tint(ShmandelColors.vermilion)
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var submitButton: some View {
        let isDisabled = capturedImage == nil || uploading
        if isSpicy {
            Button {
                captionFocused = false
                Task { await upload() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14, weight: .bold))
                        .accessibilityHidden(true)
                    Text(uploading ? "DEVELOPING..." : (relicId != nil ? "EXPOSE IN SAFELIGHT" : "SEAL IN SAFELIGHT"))
                        .font(ShmandelTypography.keycap)
                }
                .foregroundColor(ShmandelColors.spicyOnAccent.opacity(isDisabled ? 0.55 : 1.0))
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(ShmandelColors.spicyAccent.opacity(isDisabled ? 0.40 : 1.0))
                .overlay(Rectangle().stroke(ShmandelColors.spicyOutline, lineWidth: 2))
                .background(
                    Rectangle()
                        .fill(ShmandelColors.spicyAccentDeep)
                        .offset(x: 4, y: 4)
                )
            }
            .buttonStyle(BauhausPressStyle())
            .disabled(isDisabled)
        } else {
            AccentPillButton(
                title: uploading ? "Developing..." : (relicId != nil ? "Expose Relic" : "Seal Polaroid"),
                icon: "arrow.up.square.fill",
                disabled: isDisabled
            ) {
                captionFocused = false
                Task { await upload() }
            }
        }
    }

    private func syncLockedSpicyIfNeeded() {
        if effectiveLockedSpicy && !isSpicy {
            isSpicy = true
            attachLocation = false
            onSpicyChanged(true)
        }
    }

    private func upload() async {
        guard let img = capturedImage else { return }
        uploading = true
        errorText = nil
        defer { uploading = false }

        let jpeg = await Task.detached(priority: .userInitiated) {
            prepareUploadImage(img, mirrorHorizontally: false, maxDimension: 1440)
                .jpegData(compressionQuality: 0.76)
        }.value

        guard let jpeg else {
            errorText = "Failed to encode image."
            return
        }

        var lat: Double? = nil
        var lng: Double? = nil
        if !isSpicy && attachLocation,
           let coord = try? await store.location.requestOneShotLocation(timeoutSeconds: 2.0) {
            lat = coord.latitude
            lng = coord.longitude
        }

        do {
            _ = try await store.api.uploadRelic(
                relicId: relicId,
                questId: questId,
                caption: caption,
                lat: lat,
                lng: lng,
                jpegData: jpeg,
                isSpicy: isSpicy
            )
            await store.syncAll()
            onDone()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct CaptureAdaptiveCard<Content: View>: View {
    let isSpicy: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if isSpicy {
            RedRoomGlassCard(vineIntensity: 0.80, animated: true, content: content)
        } else {
            BauhausCard(content: content)
        }
    }
}

private struct SafelightSwitchCard: View {
    @Binding var isSpicy: Bool
    let lockedSpicy: Bool
    let disabled: Bool

    var body: some View {
        let borderCol = isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink

        CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(alignment: .leading, spacing: 0) {
                if isSpicy {
                    BauhausHazardStripe(primary: ShmandelColors.spicyAccent, secondary: ShmandelColors.spicyBackground, height: 8)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            Rectangle()
                                .fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.paperMuted)
                                .frame(width: 40, height: 40)
                                .overlay(Rectangle().stroke(borderCol, lineWidth: 1.8))
                            Image(systemName: isSpicy ? "flame.fill" : "flame")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.vermilion)
                        }
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("RED ROOM // SAFELIGHT")
                                .font(ShmandelTypography.monoValue)
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                            Text("Darkroom polarity & privacy lock")
                                .font(.system(.caption, design: .default))
                                .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
                        }

                        Spacer()

                        Toggle("", isOn: $isSpicy)
                            .labelsHidden()
                            .tint(ShmandelColors.spicyAccent)
                            .disabled(lockedSpicy || disabled)
                            .accessibilityLabel("Toggle Safelight Red Room mode")
                    }

                    HStack(spacing: 6) {
                        ruleTag("BLURRED", isSpicy: isSpicy)
                        ruleTag("HOLD REVEAL", isSpicy: isSpicy)
                        ruleTag("NO GPS", isSpicy: isSpicy)
                    }

                    if lockedSpicy {
                        BauhausStampBadge(
                            text: "LOCKED // MATCHING PARTNER",
                            icon: "lock.fill",
                            foreground: ShmandelColors.spicyOnAccent,
                            background: ShmandelColors.spicyAccent,
                            borderColor: ShmandelColors.spicyOutline
                        )
                    }
                }
                .padding(16)
            }
        }
    }

    private func ruleTag(_ text: String, isSpicy: Bool) -> some View {
        Text(text)
            .font(.system(.caption2, design: .monospaced).weight(.bold))
            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperMuted)
            .overlay(Rectangle().stroke(isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink, lineWidth: 1.2))
    }
}
