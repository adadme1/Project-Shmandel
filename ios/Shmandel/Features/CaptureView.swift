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

    private var flashIcon: String {
        switch controller.flashMode {
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        default: return "bolt.badge.a.fill"
        }
    }

    var body: some View {
        ZStack {
            Color(hex: 0x0C0206).ignoresSafeArea()

            if controller.permissionDenied {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 36))
                        .foregroundColor(ShmandelColors.accentGlow)
                    Text("Camera access is disabled in iOS Settings.")
                        .foregroundColor(ShmandelColors.onBackground)
                    Button("Close") { dismiss() }
                        .foregroundColor(ShmandelColors.champagneRose)
                        .frame(minHeight: 44)
                }
            } else {
                CameraPreviewRepresentable(session: controller.session)
                    .ignoresSafeArea()

                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                                .frame(width: 44, height: 44)
                                .background(ShmandelColors.surface.opacity(0.76))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.4), lineWidth: 0.9))
                        }
                        .accessibilityLabel("Close camera")
                        Spacer()
                        if controller.position == .back {
                            Button {
                                controller.cycleFlash()
                            } label: {
                                Image(systemName: flashIcon)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(controller.flashMode == .on ? ShmandelColors.accentGlow : ShmandelColors.onBackground)
                                    .frame(width: 44, height: 44)
                                    .background(ShmandelColors.surface.opacity(0.76))
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.4), lineWidth: 0.9))
                            }
                            .accessibilityLabel("Cycle flash")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                    Spacer()

                    HStack {
                        Spacer().frame(width: 52)
                        Spacer()
                        Button {
                            controller.capturePhoto { image in
                                onCaptured(image)
                                dismiss()
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(ShmandelColors.champagneRose, lineWidth: 3.5)
                                    .frame(width: 78, height: 78)
                                Circle()
                                    .fill(controller.isCapturing ? ShmandelColors.accent : ShmandelColors.satinPaper)
                                    .frame(width: 64, height: 64)
                            }
                        }
                        .disabled(controller.isCapturing)
                        .accessibilityLabel("Take photo")
                        Spacer()
                        Button {
                            controller.flipCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                                .frame(width: 50, height: 50)
                                .background(ShmandelColors.surface.opacity(0.76))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.4), lineWidth: 0.9))
                        }
                        .accessibilityLabel("Flip camera")
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 36)
                }
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .statusBarHidden(true)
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
    @StateObject private var voiceRecorder = VoiceNoteRecorder()
    @FocusState private var captionFocused: Bool

    private var effectiveLockedSpicy: Bool {
        lockedSpicy || (relicId.flatMap { id in store.relics.first(where: { $0.id == id })?.spicy } ?? false)
    }

    private var spicyBinding: Binding<Bool> {
        Binding(
            get: { isSpicy },
            set: { next in
                guard !effectiveLockedSpicy else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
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
                    RedRoomVinesOverlay(intensity: 0.78, animated: true)
                        .ignoresSafeArea()
                } else {
                    LiquidBackdrop()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if relicId != nil {
                            CaptureAdaptiveCard(isSpicy: isSpicy) {
                                HStack(spacing: 12) {
                                    WaxSealBadge(
                                        text: isSpicy ? "RED ROOM INVITE" : "OPENING HALF",
                                        icon: isSpicy ? "flame.fill" : "heart.fill",
                                        spicy: isSpicy
                                    )
                                    Text(
                                        isSpicy
                                            ? "They sealed a secret. Answer to unveil both."
                                            : "Their half awaits yours to complete the keepsake."
                                    )
                                    .font(ShmandelTypography.caption)
                                    .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.champagneRose)
                                }
                                .padding(14)
                            }
                        }

                        RedRoomToggleCard(
                            isSpicy: spicyBinding,
                            lockedSpicy: effectiveLockedSpicy,
                            disabled: uploading
                        )

                        CaptureAdaptiveCard(isSpicy: isSpicy) {
                            VStack(spacing: 14) {
                                if let img = capturedImage {
                                    ZStack(alignment: .topTrailing) {
                                        SatinPolaroidFrame(
                                            caption: caption.isEmpty ? nil : caption,
                                            dateText: isSpicy ? "AFTER DARK" : "TONIGHT",
                                            spotName: (!isSpicy && attachLocation) ? "GPS Attached" : nil,
                                            badgeText: isSpicy ? "RED ROOM" : nil,
                                            isSpicy: isSpicy
                                        ) {
                                            AdaptiveAspectLayout(
                                                aspectRatio: RelicImageCache.clampedRatio(for: img),
                                                maxHeight: 380
                                            ) {
                                                GeometryReader { geo in
                                                    Image(uiImage: img)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: geo.size.width, height: geo.size.height)
                                                        .clipped()
                                                }
                                            }
                                        }

                                        Button {
                                            capturedImage = prepareUploadImage(img, mirrorHorizontally: true, maxDimension: 1440)
                                        } label: {
                                            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(ShmandelColors.onBackground)
                                                .frame(width: 44, height: 44)
                                                .background(ShmandelColors.surface.opacity(0.86))
                                                .clipShape(Circle())
                                                .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.45), lineWidth: 0.9))
                                        }
                                        .padding(14)
                                        .accessibilityLabel("Mirror photo horizontally")
                                    }
                                } else {
                                    VStack(spacing: 10) {
                                        ZStack {
                                            Circle()
                                                .fill(
                                                    (isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent)
                                                        .opacity(0.18)
                                                )
                                                .frame(width: 78, height: 78)
                                            Circle()
                                                .stroke(ShmandelColors.champagneRose.opacity(0.42), lineWidth: 1)
                                                .frame(width: 78, height: 78)
                                            Image(systemName: isSpicy ? "flame.fill" : "camera.aperture")
                                                .font(.system(size: 32, weight: .semibold))
                                                .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)
                                        }

                                        Text(
                                            relicId != nil
                                                ? (isSpicy ? "Answer in the Red Room" : "Respond With Your Frame")
                                                : (isSpicy ? "Whisper After Dark" : "Velvet & Candlelight")
                                        )
                                        .font(ShmandelTypography.editorialHeader(19))
                                        .foregroundColor(ShmandelColors.onBackground)

                                        Text(
                                            isSpicy
                                                ? "Heats up your vault with blurred preview & hold-to-unveil."
                                                : "Your half stays double-blind until both frames meet."
                                        )
                                        .font(ShmandelTypography.caption)
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.onSurfaceMuted)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 12)
                                    }
                                    .frame(height: 220)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(
                                                (isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant)
                                                    .opacity(0.60)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                    .stroke(
                                                        (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose)
                                                            .opacity(0.32),
                                                        style: StrokeStyle(lineWidth: 1, dash: [6, 5])
                                                    )
                                            )
                                    )
                                }

                                HStack(spacing: 10) {
                                    GlassPillButton(title: "Camera", icon: "camera.fill") {
                                        captionFocused = false
                                        showCamera = true
                                    }
                                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                        HStack(spacing: 7) {
                                            Image(systemName: "photo.on.rectangle")
                                                .font(.system(size: 13, weight: .semibold))
                                            Text("Library")
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .foregroundColor(ShmandelColors.onBackground)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 12)
                                        .frame(minHeight: 46)
                                        .background(Capsule().fill(ShmandelColors.surfaceElevated.opacity(0.90)))
                                        .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.32), lineWidth: 1))
                                    }
                                    .buttonStyle(ShmandelPressStyle())
                                }
                            }
                            .padding(16)
                        }

                        CaptureAdaptiveCard(isSpicy: isSpicy) {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionEyebrow(
                                    text: "Whispered Note",
                                    icon: "quote.opening",
                                    tint: isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose
                                )

                                TextField("Write a line for the back of the print...", text: $caption)
                                    .font(ShmandelTypography.handwrittenCaption(15))
                                    .focused($captionFocused)
                                    .submitLabel(.done)
                                    .onSubmit { captionFocused = false }
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .padding(14)
                                    .background(
                                        (isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated)
                                            .opacity(0.85)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(
                                                (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose)
                                                    .opacity(0.30),
                                                lineWidth: 0.9
                                            )
                                    )

                                VoiceNoteRecorderCard(
                                    recorder: voiceRecorder,
                                    isSpicy: isSpicy,
                                    disabled: uploading
                                )
                                .padding(.top, 4)

                                if isSpicy {
                                    HStack(spacing: 8) {
                                        Image(systemName: "location.slash.fill")
                                            .font(.system(size: 13))
                                            .foregroundColor(ShmandelColors.spicyAccentGlow)
                                        Text("Location stripped · Kept off the map")
                                            .font(ShmandelTypography.caption)
                                            .foregroundColor(ShmandelColors.spicyTextMuted)
                                    }
                                    .padding(.top, 2)
                                } else {
                                    Toggle("Attach our GPS spot pin", isOn: $attachLocation)
                                        .tint(ShmandelColors.accent)
                                        .foregroundColor(ShmandelColors.onBackground)
                                        .font(ShmandelTypography.bodyMedium)
                                }
                            }
                            .padding(16)
                        }

                        if let errorText {
                            Text(errorText)
                                .font(ShmandelTypography.caption)
                                .foregroundColor(ShmandelColors.danger)
                        }

                        AccentPillButton(
                            title: uploading
                                ? "Developing..."
                                : (isSpicy
                                    ? (relicId != nil ? "Unveil Red Room Pair" : "Seal in Red Room")
                                    : (relicId != nil ? "Expose Keepsake Pair" : "Seal Keepsake")),
                            icon: isSpicy ? "flame.fill" : "heart.fill",
                            disabled: capturedImage == nil || uploading || voiceRecorder.isRecording,
                            spicy: isSpicy
                        ) {
                            captionFocused = false
                            Task { await upload() }
                        }
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
                .onTapGesture {
                    captionFocused = false
                }
            }
            .animation(.easeInOut(duration: 0.35), value: isSpicy)
            .navigationTitle(isSpicy ? "Red Room" : "Boudoir Darkroom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        captionFocused = false
                        voiceRecorder.clear()
                        onCancel()
                    }
                    .foregroundColor(ShmandelColors.champagneRose)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { captionFocused = false }
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)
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
            .onDisappear {
                voiceRecorder.stop()
                VoiceNotePlayer.shared.stop()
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
        .preferredColorScheme(.dark)
        .overlay {
            if isSpicy && scenePhase != .active {
                RedRoomPrivacyVeil()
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

        VoiceNotePlayer.shared.stop()
        let audioData = voiceRecorder.recordedData()
        let audioDurationMs = audioData != nil ? voiceRecorder.recordedDurationMs : nil

        do {
            _ = try await store.api.uploadRelic(
                relicId: relicId,
                questId: questId,
                caption: caption,
                lat: lat,
                lng: lng,
                jpegData: jpeg,
                isSpicy: isSpicy,
                audioData: audioData,
                audioDurationMs: audioDurationMs
            )
            voiceRecorder.clear()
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
            RedRoomGlassCard(vineIntensity: 0.85, animated: true, content: content)
        } else {
            LiquidGlassCard(content: content)
        }
    }
}

private struct RedRoomToggleCard: View {
    @Binding var isSpicy: Bool
    let lockedSpicy: Bool
    let disabled: Bool

    var body: some View {
        CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill((isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.surfaceElevated).opacity(0.9))
                            .frame(width: 40, height: 40)
                            .overlay(
                                Circle()
                                    .stroke(
                                        (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)
                                            .opacity(0.45),
                                        lineWidth: 0.9
                                    )
                            )
                        Image(systemName: isSpicy ? "flame.fill" : "flame")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.champagneRose)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isSpicy ? "Red Room Mode" : "Candlelight Mode")
                            .font(ShmandelTypography.editorialHeader(16))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onBackground)
                        Text(
                            isSpicy
                                ? "Silk veil · Hold to reveal · GPS stripped"
                                : "Toggle on for private after-dark keepsakes"
                        )
                        .font(ShmandelTypography.caption)
                        .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.onSurfaceMuted)
                    }

                    Spacer()

                    Toggle("Red Room Mode", isOn: $isSpicy)
                        .labelsHidden()
                        .tint(ShmandelColors.spicyAccent)
                        .disabled(lockedSpicy || disabled)
                }

                if lockedSpicy {
                    WaxSealBadge(text: "RED ROOM · ANSWERING PARTNER", icon: "lock.fill", spicy: true)
                }
            }
            .padding(16)
        }
    }
}
