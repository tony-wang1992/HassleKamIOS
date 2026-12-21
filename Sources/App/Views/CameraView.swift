import SwiftUI
import UniformTypeIdentifiers

struct CameraView: View {
    @ObservedObject var engine: CameraEngine
    let isOnboardingActive: Bool
    let triggerX2DBoot: () -> Void

    @StateObject private var motion = MotionLevelManager()
    @ObservedObject private var framing: FramingAssistantEngine

    @State private var selectedControl: ManualControlType? = nil
    @State private var landscapeTab: LandscapeControlTab = .mode
    @State private var showLUTImporter: Bool = false
    @State private var showGallerySheet: Bool = false
    @State private var showSettingsSheet: Bool = false
    @State private var focusReticlePoint: CGPoint? = nil

    private enum LandscapeControlTab: String, CaseIterable, Identifiable {
        case mode = "模式"
        case preset = "滤镜"
        case manual = "手动"

        var id: String { rawValue }
    }

    private let hasselbladOrange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.2"
    }

    init(engine: CameraEngine, isOnboardingActive: Bool = false, triggerX2DBoot: @escaping () -> Void) {
        self.engine = engine
        self.isOnboardingActive = isOnboardingActive
        self.triggerX2DBoot = triggerX2DBoot
        self._framing = ObservedObject(wrappedValue: engine.framingAssistant)
    }

    private var bodyBackground: Color {
        if engine.bodyMode == .x2d && engine.x2dTheme == .mossGreen {
            return Color(red: 0.095, green: 0.130, blue: 0.108)
        }
        return Color(red: 0.04, green: 0.04, blue: 0.042)
    }

    private func viewfinderAspect(isLandscape: Bool) -> CGFloat {
        engine.bodyMode == .xpan ? (65.0 / 24.0) : engine.x2dAspect.displayAspectRatio(isLandscape: isLandscape)
    }

    var body: some View {
        GeometryReader { rootGeo in
            let isLandscape = rootGeo.size.width > rootGeo.size.height

            ZStack {
                bodyBackground
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.3), value: engine.bodyMode)
                    .animation(.easeInOut(duration: 0.3), value: engine.x2dTheme)

                // Invisible observer for 180-degree landscape flips and programmatic geometry updates
                OrientationObserverView { orientation in
                    engine.updateInterfaceOrientation(orientation)
                    motion.updateInterfaceOrientation(orientation)
                    focusReticlePoint = nil
                }
                .allowsHitTesting(false)
                .frame(width: 0, height: 0)

                if isLandscape {
                    landscapeCameraLayout
                } else {
                    portraitCameraLayout
                }

                // Status toast banner
                if let banner = engine.statusBanner {
                    VStack {
                        Text(banner)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().stroke(hasselbladOrange.opacity(0.65), lineWidth: 0.8))
                            .padding(.top, isLandscape ? 12 : 52)
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .animation(.easeInOut(duration: 0.2), value: engine.statusBanner)
                    .allowsHitTesting(false)
                }

                if engine.permissionDenied {
                    permissionOverlay
                }
            }
        }
        .onAppear {
            OrientationManager.shared.apply(mode: engine.orientationMode)
            let initialOri = OrientationManager.shared.currentInterfaceOrientation()
            engine.updateInterfaceOrientation(initialOri)
            motion.updateInterfaceOrientation(initialOri)
            if !isOnboardingActive {
                engine.start()
                motion.start()
            }
        }
        .onChange(of: isOnboardingActive) { active in
            if !active {
                engine.start()
                motion.start()
            }
        }
        .onDisappear {
            engine.stop()
            motion.stop()
        }
        .fileImporter(
            isPresented: $showLUTImporter,
            allowedContentTypes: [UTType(filenameExtension: "cube") ?? .plainText],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                engine.importCubeLUTs(urls: urls)
            }
        }
        .sheet(isPresented: $showGallerySheet) {
            PhotoGallerySheet(engine: engine, systemLibrary: engine.systemPhotoLibrary)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsSheet(
                engine: engine,
                onImportLUT: { showLUTImporter = true },
                onReplayX2DBoot: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        triggerX2DBoot()
                    }
                }
            )
        }
    }

    // MARK: - Portrait & Landscape Layouts

    private var portraitCameraLayout: some View {
        VStack(spacing: 8) {
            topBar
            viewfinderSection(isLandscape: false)
            modeStrip
            lensSelectorBar
            presetStrip
            manualControlBar
            if let control = selectedControl {
                manualSliderPanel(for: control)
            }
            bottomShutterDeck
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var landscapeCameraLayout: some View {
        HStack(spacing: 8) {
            landscapeLeftToolRail
                .frame(width: 54)

            VStack(spacing: 5) {
                lensSelectorBar
                viewfinderSection(isLandscape: true)
                landscapeBottomControlDock
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            landscapeRightShutterDeck
                .frame(width: 78)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var landscapeLeftToolRail: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                // Quick orientation toggle back to portrait
                Button {
                    engine.toggleLandscapeShooting()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "iphone")
                            .font(.system(size: 13, weight: .semibold))
                        Text("竖屏")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(engine.orientationMode == .landscape ? .black : .white.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(engine.orientationMode == .landscape ? hasselbladOrange : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                }

                // Dual-body switch: XPAN <-> X2D II
                Button {
                    SoundAndHapticsManager.shared.tick()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        engine.bodyMode = (engine.bodyMode == .xpan) ? .x2d : .xpan
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(engine.bodyMode == .xpan ? "XPAN" : "X2D")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                        Text(engine.bodyMode == .xpan ? "65:24" : engine.x2dAspect.rawValue)
                            .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(hasselbladOrange)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                }

                // Aspect switch when in X2D II (4:3 <-> 16:9)
                if engine.bodyMode == .x2d {
                    Button {
                        SoundAndHapticsManager.shared.tick()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            engine.x2dAspect = (engine.x2dAspect == .ratio4x3) ? .ratio16x9 : .ratio4x3
                        }
                    } label: {
                        Text(engine.x2dAspect == .ratio4x3 ? "切16:9" : "切4:3")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.88))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                // LUNA.4I AI HDR pill
                Button {
                    SoundAndHapticsManager.shared.tick()
                    engine.aiHDREnabled.toggle()
                    engine.showBanner(engine.aiHDREnabled ? "LUNA.4I AI HDR 已开启" : "LUNA.4I AI HDR 已关闭")
                } label: {
                    Text("HDR")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(engine.aiHDREnabled ? .black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(engine.aiHDREnabled ? gold : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                // LUNA.FR framing assistant pill
                Button {
                    SoundAndHapticsManager.shared.tick()
                    framing.isEnabled.toggle()
                    engine.showBanner(framing.isEnabled ? "LUNA.FR 实时构图助手已开启" : "LUNA.FR 已关闭")
                } label: {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(framing.isEnabled ? .black : .white.opacity(0.78))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(framing.isEnabled ? hasselbladOrange : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                // Optical aperture starburst pill
                Button {
                    engine.cycleApertureStop()
                } label: {
                    Text(engine.apertureStop == .off ? "f/*" : engine.apertureStop.shortLabel)
                        .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                        .foregroundColor(engine.apertureStop == .off ? .white.opacity(0.75) : gold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(engine.apertureStop == .off ? 0.08 : 0.16), in: RoundedRectangle(cornerRadius: 10))
                }

                // Flash quick toggle
                Button {
                    engine.cycleFlashMode()
                } label: {
                    Image(systemName: flashIconName)
                        .font(.system(size: 14))
                        .foregroundColor(engine.flashMode == .off ? .gray : gold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                }

                // Timer quick toggle
                Button {
                    engine.cycleTimer()
                } label: {
                    Group {
                        if engine.selfTimer == .off {
                            Image(systemName: "timer")
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                        } else {
                            Text(engine.selfTimer.label)
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundColor(hasselbladOrange)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                }

                // Watermark frame menu
                watermarkMenuButton
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))

                // Settings button
                Button {
                    showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var landscapeBottomControlDock: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(LandscapeControlTab.allCases) { tab in
                    let active = landscapeTab == tab
                    Button {
                        SoundAndHapticsManager.shared.tick()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            landscapeTab = tab
                            if tab != .manual {
                                selectedControl = nil
                            }
                        }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 10, weight: active ? .bold : .medium))
                            .foregroundColor(active ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(active ? gold : Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 0.8, height: 18)

            Group {
                switch landscapeTab {
                case .mode:
                    modeStrip
                case .preset:
                    landscapeCompactPresetStrip
                case .manual:
                    manualControlBar
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }

    private var landscapeCompactPresetStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    showLUTImporter = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "cube.transparent")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(hasselbladOrange)
                        Text("LUT")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: Capsule())
                }

                ForEach(engine.allPresets) { preset in
                    let selected = engine.selectedPreset == preset
                    Button {
                        SoundAndHapticsManager.shared.tick()
                        engine.selectedPreset = preset
                    } label: {
                        HStack(spacing: 4) {
                            Text(preset.shortCode)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(selected ? hasselbladOrange : .white)
                            Text(preset.title)
                                .font(.system(size: 9.5))
                                .foregroundColor(selected ? gold : .gray)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(selected ? Color.white.opacity(0.14) : Color.white.opacity(0.06))
                                .overlay(
                                    Capsule()
                                        .stroke(selected ? hasselbladOrange : Color.clear, lineWidth: 1)
                                )
                        )
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var landscapeRightShutterDeck: some View {
        VStack {
            aiColorMenuButton(size: 46)
                .padding(.top, 4)

            Spacer()

            shutterButton(ringSize: 68, coreSize: 54, panoSquareSize: 30)

            Spacer()

            galleryThumbnailButton(size: 46)
                .padding(.bottom, 4)
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 5) {
            // Dual-body switch: XPAN <-> X2D II
            Button {
                SoundAndHapticsManager.shared.tick()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    engine.bodyMode = (engine.bodyMode == .xpan) ? .x2d : .xpan
                }
            } label: {
                HStack(spacing: 3) {
                    Text(engine.bodyMode.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                    Text(engine.bodyMode == .xpan ? "65:24" : engine.x2dAspect.rawValue)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(hasselbladOrange)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.11), in: Capsule())
            }

            // Aspect switch when in X2D II (4:3 <-> 16:9)
            if engine.bodyMode == .x2d {
                Button {
                    SoundAndHapticsManager.shared.tick()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        engine.x2dAspect = (engine.x2dAspect == .ratio4x3) ? .ratio16x9 : .ratio4x3
                    }
                } label: {
                    Text(engine.x2dAspect == .ratio4x3 ? "16:9" : "4:3")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
            }

            // LUNA.4I AI HDR pill
            Button {
                SoundAndHapticsManager.shared.tick()
                engine.aiHDREnabled.toggle()
                engine.showBanner(engine.aiHDREnabled ? "LUNA.4I AI HDR 已开启" : "LUNA.4I AI HDR 已关闭")
            } label: {
                Text("HDR")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(engine.aiHDREnabled ? .black : .white.opacity(0.7))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .background(engine.aiHDREnabled ? gold : Color.white.opacity(0.08), in: Capsule())
            }

            // LUNA.FR framing assistant pill
            Button {
                SoundAndHapticsManager.shared.tick()
                framing.isEnabled.toggle()
                engine.showBanner(framing.isEnabled ? "LUNA.FR 实时构图助手已开启" : "LUNA.FR 已关闭")
            } label: {
                Image(systemName: "viewfinder")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(framing.isEnabled ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(framing.isEnabled ? hasselbladOrange : Color.white.opacity(0.08), in: Capsule())
            }

            // Optical aperture starburst pill
            Button {
                engine.cycleApertureStop()
            } label: {
                Text(engine.apertureStop == .off ? "f/*" : engine.apertureStop.shortLabel)
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundColor(engine.apertureStop == .off ? .white.opacity(0.7) : gold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(engine.apertureStop == .off ? 0.08 : 0.16), in: Capsule())
            }

            Spacer(minLength: 2)

            // Quick landscape toggle (works even with iOS Portrait Orientation Lock enabled)
            Button {
                engine.toggleLandscapeShooting()
            } label: {
                Image(systemName: "iphone.landscape")
                    .font(.system(size: 13))
                    .foregroundColor(engine.orientationMode == .landscape ? hasselbladOrange : .white.opacity(0.8))
            }

            // Flash quick toggle
            Button {
                engine.cycleFlashMode()
            } label: {
                Image(systemName: flashIconName)
                    .font(.system(size: 13))
                    .foregroundColor(engine.flashMode == .off ? .gray : gold)
            }

            // Timer quick toggle
            Button {
                engine.cycleTimer()
            } label: {
                if engine.selfTimer == .off {
                    Image(systemName: "timer")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)
                } else {
                    Text(engine.selfTimer.label)
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundColor(hasselbladOrange)
                }
            }

            // Watermark frame menu (10 frames across 4 categories)
            watermarkMenuButton

            // Settings button
            Button {
                showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.82))
            }
        }
        .padding(.horizontal, 2)
    }

    private var watermarkMenuButton: some View {
        Menu {
            Section("经典与专业") {
                ForEach(WatermarkStyle.allCases.filter { !$0.isNoel }) { style in
                    Button {
                        engine.watermarkStyle = style
                    } label: {
                        Label(style.title, systemImage: engine.watermarkStyle == style ? "checkmark" : "photo.artframe")
                    }
                }
            }
            Section("圣诞限定 8.0 Noel") {
                ForEach(WatermarkStyle.allCases.filter { $0.isNoel }) { style in
                    Button {
                        engine.watermarkStyle = style
                    } label: {
                        Label(style.title, systemImage: engine.watermarkStyle == style ? "checkmark" : "sparkles")
                    }
                }
            }
        } label: {
            Image(systemName: engine.watermarkStyle == .none ? "photo" : "photo.artframe")
                .font(.system(size: 14))
                .foregroundColor(engine.watermarkStyle == .none ? .gray : (engine.watermarkStyle.isNoel ? gold : hasselbladOrange))
        }
    }

    private var flashIconName: String {
        switch engine.flashMode {
        case .on: return "bolt.fill"
        case .auto: return "bolt.badge.a.fill"
        default: return "bolt.slash"
        }
    }

    // MARK: - Viewfinder

    private func viewfinderSection(isLandscape: Bool) -> some View {
        GeometryReader { geo in
            let containerW = geo.size.width
            let containerH = geo.size.height
            let ratio = viewfinderAspect(isLandscape: isLandscape)
            let frameW = min(containerW, containerH * ratio)
            let frameH = frameW / ratio

            ZStack {
                Color.black.opacity(0.65)

                ZStack {
                    MetalPreviewView(engine: engine) { normPt in
                        engine.focusAt(normalizedPoint: normPt)
                        focusReticlePoint = CGPoint(x: normPt.x * frameW, y: normPt.y * frameH)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            focusReticlePoint = nil
                        }
                    }
                    .colorInvertIf(engine.showNegativeFlash)
                    .blur(radius: engine.isSwitchingLens ? 10 : 0)
                    .animation(.easeOut(duration: 0.16), value: engine.isSwitchingLens)

                    // Grid overlay
                    if engine.gridStyle != .none {
                        ViewfinderGridOverlay(style: engine.gridStyle)
                            .stroke(Color.white.opacity(0.24), lineWidth: 0.65)
                            .allowsHitTesting(false)
                    }

                    // 60Hz electronic horizon level
                    if engine.showLevel {
                        HorizonLevelOverlay(rollDegrees: motion.rollDegrees, isLevel: motion.isLevel, accent: hasselbladOrange)
                    }

                    // LUNA.FR Subject Detection Box
                    if framing.isEnabled, let box = framing.subjectBox {
                        let rect = CGRect(
                            x: box.minX * frameW,
                            y: box.minY * frameH,
                            width: box.width * frameW,
                            height: box.height * frameH
                        )
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(gold.opacity(0.85), style: StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .allowsHitTesting(false)
                    }

                    // Tap-to-focus reticle
                    if let pt = focusReticlePoint {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(hasselbladOrange, lineWidth: 1.5)
                            .frame(width: 56, height: 56)
                            .position(pt)
                            .allowsHitTesting(false)
                    }

                    // Viewfinder corner badges
                    VStack {
                        HStack {
                            if engine.isRecordingLiveClip {
                                HStack(spacing: 4) {
                                    Circle().fill(Color.red).frame(width: 7, height: 7)
                                    Text("LIVE 3s")
                                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.62), in: Capsule())
                            } else if engine.isRecordingPano {
                                HStack(spacing: 5) {
                                    Image(systemName: "pano.fill").font(.caption2)
                                    Text("扫拍中 \(engine.panoFrameCount)/14 · 再按完成")
                                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                }
                                .foregroundColor(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(gold, in: Capsule())
                            } else if engine.isAwaitingSecondExposure {
                                HStack(spacing: 6) {
                                    Text("双曝 1/2 已锁定（\(engine.doubleExposureBlend.rawValue)）")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(hasselbladOrange, in: Capsule())
                                    Button("取消") { engine.cancelDoubleExposure() }
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.7), in: Capsule())
                                }
                            }
                            Spacer()
                            if engine.bodyMode == .xpan {
                                Text("XPAN 65:24")
                                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                                    .foregroundColor(gold.opacity(0.85))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.45), in: Capsule())
                            }
                        }
                        .padding(8)

                        Spacer()

                        // LUNA.FR floating recommendation pill
                        if framing.isEnabled && !framing.guidanceText.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.caption2)
                                    .foregroundColor(gold)
                                Text(framing.guidanceText)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                if let rec = framing.recommendedPreset, rec != engine.selectedPreset {
                                    Button("应用") {
                                        SoundAndHapticsManager.shared.tick()
                                        engine.selectedPreset = rec
                                        engine.showBanner("已应用 LUNA.FR 推荐：\(rec.title)")
                                    }
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(gold, in: Capsule())
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .padding(.bottom, 8)
                        }
                    }

                    // Self-timer countdown overlay
                    if engine.countdownRemaining > 0 {
                        Text("\(engine.countdownRemaining)")
                            .font(.system(size: 72, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.65), radius: 12)
                    }

                    // Night ART accumulation ring
                    if engine.isRecordingNightArt {
                        VStack(spacing: 8) {
                            ProgressView(value: engine.nightArtProgress)
                                .progressViewStyle(.circular)
                                .tint(gold)
                                .scaleEffect(1.5)
                            Text("夜景 ART 合成 \(Int(engine.nightArtProgress * 100))%")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.65), in: Capsule())
                        }
                    }
                }
                .frame(width: frameW, height: frameH)
                .clipped()
                .overlay(
                    Rectangle()
                        .stroke(engine.bodyMode == .x2d && engine.x2dTheme == .mossGreen ? gold.opacity(0.28) : Color.white.opacity(0.18), lineWidth: 0.9)
                )

                // Floating translucent sliders in landscape so the viewfinder never jumps in size
                if isLandscape {
                    VStack {
                        Spacer()
                        if landscapeTab == .manual, let control = selectedControl {
                            manualSliderPanel(for: control)
                                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12), lineWidth: 0.6))
                                .padding(.horizontal, 12)
                                .padding(.bottom, 8)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else if landscapeTab == .preset && engine.selectedPreset != .original {
                            HStack(spacing: 8) {
                                Text("滤镜强度")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white.opacity(0.85))
                                Slider(value: $engine.presetIntensity, in: 0...1)
                                    .tint(hasselbladOrange)
                                Text("\(Int(engine.presetIntensity * 100))%")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundColor(gold)
                                    .frame(width: 34, alignment: .trailing)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.72), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.6))
                            .frame(maxWidth: min(containerW * 0.68, 360))
                            .padding(.bottom, 8)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                    .animation(.easeInOut(duration: 0.16), value: landscapeTab)
                    .animation(.easeInOut(duration: 0.16), value: selectedControl)
                }
            }
            .frame(width: containerW, height: containerH)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: - 9 Shooting Modes Strip

    private var modeStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ShootingMode.allCases) { mode in
                    let isSelected = engine.shootingMode == mode
                    Button {
                        SoundAndHapticsManager.shared.tick()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            engine.shootingMode = mode
                            if mode != .doubleExposure {
                                engine.firstExposureImage = nil
                                engine.isAwaitingSecondExposure = false
                            }
                            if mode == .xpanPano {
                                engine.bodyMode = .xpan
                            }
                        }
                    } label: {
                        Text(mode.shortBadge)
                            .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                            .foregroundColor(isSelected ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? hasselbladOrange : Color.white.opacity(0.07),
                                in: Capsule()
                            )
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - Lens Selector & Telemetry

    private var lensSelectorBar: some View {
        HStack(spacing: 6) {
            ForEach(engine.availableLenses) { lens in
                let isSelected = engine.activeLens == lens && !engine.isUsingFrontCamera
                Button {
                    engine.selectLens(lens)
                } label: {
                    Text(lens.label)
                        .font(.system(size: 10, weight: isSelected ? .bold : .medium).monospacedDigit())
                        .foregroundColor(isSelected ? .black : .white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(isSelected ? hasselbladOrange : Color.white.opacity(0.10), in: Capsule())
                }
            }

            Button {
                engine.toggleFrontBackCamera()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath.camera")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(engine.isUsingFrontCamera ? hasselbladOrange : .white.opacity(0.8))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }

            Spacer()

            Text("f/\(String(format: "%.1f", engine.currentAperture))  \(formatShutterShort(engine.currentShutter))  ISO \(engine.currentISO)")
                .font(.system(size: 10).monospacedDigit())
                .foregroundColor(.white.opacity(0.68))
        }
    }

    // MARK: - 19 Film Presets & Custom 3D LUT Strip

    private var presetStrip: some View {
        VStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Button {
                        showLUTImporter = true
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "cube.transparent")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(hasselbladOrange)
                            Text("导入LUT")
                                .font(.system(size: 9))
                                .foregroundColor(.gray)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    }

                    ForEach(engine.allPresets) { preset in
                        let selected = engine.selectedPreset == preset
                        Button {
                            SoundAndHapticsManager.shared.tick()
                            engine.selectedPreset = preset
                        } label: {
                            VStack(spacing: 2) {
                                Text(preset.shortCode)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(selected ? hasselbladOrange : .white)
                                Text(preset.title)
                                    .font(.system(size: 9))
                                    .foregroundColor(selected ? gold : .gray)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(selected ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(selected ? hasselbladOrange : Color.clear, lineWidth: 1)
                                    )
                            )
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Text("滤镜强度")
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
                Slider(value: $engine.presetIntensity, in: 0...1)
                    .tint(hasselbladOrange)
                Text("\(Int(engine.presetIntensity * 100))%")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 32, alignment: .trailing)
            }
        }
    }

    // MARK: - Pro Manual Parameters Bar

    private var manualControlBar: some View {
        HStack(spacing: 6) {
            ForEach(ManualControlType.allCases) { item in
                let isSelected = selectedControl == item
                Button {
                    SoundAndHapticsManager.shared.tick()
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedControl = isSelected ? nil : item
                    }
                } label: {
                    VStack(spacing: 1) {
                        Text(item.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isSelected ? hasselbladOrange : .white.opacity(0.85))
                        Text(manualValueLabel(for: item))
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.05)))
                }
            }
        }
    }

    @ViewBuilder
    private func manualSliderPanel(for control: ManualControlType) -> some View {
        HStack(spacing: 10) {
            switch control {
            case .ev:
                Slider(value: Binding(get: { Double(engine.evBias) }, set: { engine.setExposureBias(Float($0)) }), in: -2.5...2.5, step: 0.1)
                    .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }
            case .iso:
                Slider(value: Binding(get: { Double(engine.isoValue) }, set: { engine.setManualISOAndShutter(iso: Float($0), shutter: engine.shutterSeconds) }), in: Double(engine.minISO)...Double(engine.maxISO))
                    .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }
            case .shutter:
                Slider(value: Binding(get: { log2(max(engine.shutterSeconds, 1.0 / 8000.0)) }, set: { engine.setManualISOAndShutter(iso: engine.isoValue, shutter: pow(2.0, $0)) }), in: log2(engine.minShutter)...log2(engine.maxShutter))
                    .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }
            case .whiteBalance:
                Slider(value: Binding(get: { Double(engine.kelvinWB) }, set: { engine.setManualWhiteBalance(kelvin: Float($0)) }), in: 2500...8500, step: 100)
                    .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoWB() }
            case .focus:
                Slider(value: Binding(get: { Double(engine.focusPosition) }, set: { engine.setManualFocus(Float($0)) }), in: 0.0...1.0)
                    .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoFocus() }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    private func autoResetButton(action: @escaping () -> Void) -> some View {
        Button("AUTO", action: action)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.88), in: Capsule())
    }

    // MARK: - Bottom Shutter Deck & Reusable Controls

    private var bottomShutterDeck: some View {
        HStack {
            galleryThumbnailButton(size: 50)

            Spacer()

            shutterButton(ringSize: 72, coreSize: 58, panoSquareSize: 34)

            Spacer()

            aiColorMenuButton(size: 50)
        }
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    private func galleryThumbnailButton(size: CGFloat) -> some View {
        Button {
            showGallerySheet = true
        } label: {
            Group {
                if let thumb = engine.lastCapturedImage {
                    Image(uiImage: thumb).resizable().scaledToFill()
                } else {
                    Color.white.opacity(0.08)
                        .overlay(
                            Image(systemName: engine.photoStorageLocation == .inApp ? "photo.stack" : "photo.on.rectangle")
                                .foregroundColor(.gray)
                        )
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.28), lineWidth: 1))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: engine.photoStorageLocation == .inApp ? "folder.fill" : "photo.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .padding(3)
                    .background(Color.black.opacity(0.72), in: Circle())
                    .padding(2)
            }
        }
    }

    private func shutterButton(ringSize: CGFloat, coreSize: CGFloat, panoSquareSize: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(engine.isRecordingPano ? gold : Color.white.opacity(0.85), lineWidth: 3)
                .frame(width: ringSize, height: ringSize)
            Circle()
                .fill(engine.isRecordingPano ? Color.red : hasselbladOrange)
                .frame(width: engine.isRecordingPano ? panoSquareSize : coreSize, height: engine.isRecordingPano ? panoSquareSize : coreSize)
                .clipShape(RoundedRectangle(cornerRadius: engine.isRecordingPano ? 8 : coreSize / 2))
                .scaleEffect(engine.isCapturing ? 0.88 : 1.0)
                .animation(.easeOut(duration: 0.14), value: engine.isCapturing)
                .animation(.easeInOut(duration: 0.18), value: engine.isRecordingPano)
        }
        .contentShape(Circle())
        .onTapGesture {
            engine.triggerShutter()
        }
        .onLongPressGesture(minimumDuration: 0.65) {
            triggerX2DBoot()
        }
    }

    private func aiColorMenuButton(size: CGFloat) -> some View {
        Menu {
            ForEach(AIColorStyle.allCases) { style in
                Button {
                    engine.selectedPreset = style.linkedPreset
                    engine.showBanner("AI 色彩：\(style.title)")
                } label: {
                    Label("\(style.title) · \(style.subtitle)", systemImage: engine.selectedPreset == style.linkedPreset ? "checkmark" : "paintpalette")
                }
            }
            Divider()
            Button {
                triggerX2DBoot()
            } label: {
                Label("播放 X2D II 开机光影", systemImage: "sparkles")
            }
        } label: {
            VStack(spacing: 1) {
                Text("H")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .foregroundColor(hasselbladOrange)
                Text("v\(appVersion)")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(gold)
            }
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.14), lineWidth: 0.8))
        }
    }

    private var permissionOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.largeTitle).foregroundColor(hasselbladOrange)
            Text("请在系统设置中开启相机权限").font(.headline).foregroundColor(.white)
            Button("前往设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(hasselbladOrange, in: Capsule())
            .foregroundColor(.black)
        }
        .padding(24)
        .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Helpers

    private func manualValueLabel(for control: ManualControlType) -> String {
        switch control {
        case .ev: return String(format: "%+.1f", engine.evBias)
        case .iso: return engine.isAutoExposure ? "AUTO" : "\(Int(engine.isoValue))"
        case .shutter: return engine.isAutoExposure ? "AUTO" : formatShutterShort(engine.shutterSeconds)
        case .whiteBalance: return engine.isAutoWB ? "AUTO" : "\(Int(engine.kelvinWB))K"
        case .focus: return engine.isAutoFocus ? "AF" : String(format: "%.2f", engine.focusPosition)
        }
    }

    private func formatShutterShort(_ sec: Double) -> String {
        if sec >= 1.0 { return String(format: "%.1fs", sec) }
        guard sec > 0 else { return "AUTO" }
        return "1/\(max(1, Int(round(1.0 / sec))))"
    }
}

// MARK: - Helper Modifier & Overlays

private extension View {
    @ViewBuilder
    func colorInvertIf(_ active: Bool) -> some View {
        if active {
            self.colorInvert()
        } else {
            self
        }
    }
}

struct ViewfinderGridOverlay: Shape {
    let style: GridStyle

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch style {
        case .none:
            break
        case .ruleOfThirds:
            for i in 1...2 {
                let x = rect.width * CGFloat(i) / 3.0
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: rect.height))
                let y = rect.height * CGFloat(i) / 3.0
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: rect.width, y: y))
            }
        case .goldenRatio:
            let g1: CGFloat = 0.382
            let g2: CGFloat = 0.618
            for f in [g1, g2] {
                path.move(to: CGPoint(x: rect.width * f, y: 0))
                path.addLine(to: CGPoint(x: rect.width * f, y: rect.height))
                path.move(to: CGPoint(x: 0, y: rect.height * f))
                path.addLine(to: CGPoint(x: rect.width, y: rect.height * f))
            }
        case .crosshair:
            let cx = rect.midX
            let cy = rect.midY
            path.move(to: CGPoint(x: cx - 18, y: cy))
            path.addLine(to: CGPoint(x: cx + 18, y: cy))
            path.move(to: CGPoint(x: cx, y: cy - 18))
            path.addLine(to: CGPoint(x: cx, y: cy + 18))
        }
        return path
    }
}

struct HorizonLevelOverlay: View {
    let rollDegrees: Double
    let isLevel: Bool
    let accent: Color

    var body: some View {
        ZStack {
            HStack(spacing: 42) {
                Rectangle().fill(Color.white.opacity(0.55)).frame(width: 14, height: 1)
                Rectangle().fill(Color.white.opacity(0.55)).frame(width: 14, height: 1)
            }
            Rectangle()
                .fill(isLevel ? accent : Color.white.opacity(0.85))
                .frame(width: 36, height: isLevel ? 2.0 : 1.2)
                .rotationEffect(.degrees(-rollDegrees))
        }
        .allowsHitTesting(false)
    }
}
