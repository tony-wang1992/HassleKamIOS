import SwiftUI
import UniformTypeIdentifiers

struct CameraView: View {
    @StateObject private var engine = CameraEngine()
    @StateObject private var motion = MotionLevelManager()

    @State private var selectedControl: ManualControlType? = nil
    @State private var showGrid: Bool = true
    @State private var showLevel: Bool = true
    @State private var showLUTImporter: Bool = false
    @State private var showPreviewSheet: Bool = false
    @State private var focusReticlePoint: CGPoint? = nil

    private let hasselbladOrange = Color(red: 1.0, green: 0.416, blue: 0.0)

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.04).ignoresSafeArea()

            VStack(spacing: 10) {
                topBar
                viewfinderSection
                lensSelectorBar
                presetStrip
                manualControlBar
                if let control = selectedControl {
                    manualSliderPanel(for: control)
                }
                bottomShutterDeck
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if let banner = engine.statusBanner {
                VStack {
                    Text(banner)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(hasselbladOrange.opacity(0.6), lineWidth: 0.8))
                        .padding(.top, 52)
                    Spacer()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .animation(.easeInOut(duration: 0.2), value: engine.statusBanner)
            }

            if engine.permissionDenied {
                permissionOverlay
            }
        }
        .onAppear {
            engine.start()
            motion.start()
        }
        .onDisappear {
            engine.stop()
            motion.stop()
        }
        .fileImporter(
            isPresented: $showLUTImporter,
            allowedContentTypes: [UTType(filenameExtension: "cube") ?? .plainText],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                engine.importCubeLUT(url: first)
            }
        }
        .sheet(isPresented: $showPreviewSheet) {
            if let img = engine.lastCapturedImage {
                PhotoPreviewSheet(image: img, meta: engine.lastCapturedMeta)
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 10) {
            // Body mode switcher: X2D II 4:3 <-> XPAN 65:24
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    engine.bodyMode = (engine.bodyMode == .x2d) ? .xpan : .x2d
                }
            } label: {
                HStack(spacing: 6) {
                    Text(engine.bodyMode.rawValue)
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                    Text(engine.bodyMode.subtitle)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundColor(hasselbladOrange)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.10), in: Capsule())
            }

            // Capture mode cycle
            Menu {
                ForEach(CaptureMode.allCases) { mode in
                    Button {
                        engine.captureMode = mode
                        if mode != .doubleExposure {
                            engine.firstExposureImage = nil
                            engine.isAwaitingSecondExposure = false
                        }
                    } label: {
                        Label(mode.rawValue, systemImage: engine.captureMode == mode ? "checkmark" : "camera")
                    }
                }
            } label: {
                Text(engine.captureMode.rawValue)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(engine.captureMode == .standard ? .white : hasselbladOrange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }

            Spacer()

            // Watermark frame switcher
            Menu {
                ForEach(WatermarkStyle.allCases) { style in
                    Button {
                        engine.watermarkStyle = style
                    } label: {
                        Label(style.rawValue, systemImage: engine.watermarkStyle == style ? "checkmark" : "photo.artframe")
                    }
                }
            } label: {
                Image(systemName: engine.watermarkStyle == .none ? "photo" : "photo.artframe")
                    .font(.system(size: 16))
                    .foregroundColor(engine.watermarkStyle == .none ? .gray : hasselbladOrange)
            }

            // Grid toggle
            Button {
                showGrid.toggle()
            } label: {
                Image(systemName: "grid")
                    .font(.system(size: 15))
                    .foregroundColor(showGrid ? .white : .gray)
            }

            // Level toggle
            Button {
                showLevel.toggle()
            } label: {
                Image(systemName: "level")
                    .font(.system(size: 15))
                    .foregroundColor(showLevel ? .white : .gray)
            }

            // Import .cube 3D LUT
            Button {
                showLUTImporter = true
            } label: {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 16))
                    .foregroundColor(hasselbladOrange)
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Viewfinder

    private var viewfinderSection: some View {
        GeometryReader { geo in
            let containerW = geo.size.width
            let containerH = geo.size.height
            let ratio = engine.bodyMode.displayAspectRatio
            let frameW = min(containerW, containerH * ratio)
            let frameH = frameW / ratio

            ZStack {
                Color.black

                ZStack {
                    MetalPreviewView(engine: engine) { normPt in
                        engine.focusAt(normalizedPoint: normPt)
                        focusReticlePoint = CGPoint(x: normPt.x * frameW, y: normPt.y * frameH)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            focusReticlePoint = nil
                        }
                    }

                    if showGrid {
                        GridOverlay()
                            .stroke(Color.white.opacity(0.22), lineWidth: 0.6)
                    }

                    if showLevel {
                        HorizonLevelOverlay(rollDegrees: motion.rollDegrees, isLevel: motion.isLevel, accent: hasselbladOrange)
                    }

                    if let pt = focusReticlePoint {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(hasselbladOrange, lineWidth: 1.5)
                            .frame(width: 56, height: 56)
                            .position(pt)
                    }

                    if engine.isAwaitingSecondExposure {
                        VStack {
                            HStack {
                                Text("双曝 1/2 已锁定")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(hasselbladOrange, in: Capsule())
                                Spacer()
                                Button("取消") {
                                    engine.cancelDoubleExposure()
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.black.opacity(0.65), in: Capsule())
                            }
                            .padding(8)
                            Spacer()
                        }
                    }
                }
                .frame(width: frameW, height: frameH)
                .clipped()
                .overlay(
                    Rectangle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                )
            }
            .frame(width: containerW, height: containerH)
        }
    }

    // MARK: - Lens Selector

    private var lensSelectorBar: some View {
        HStack(spacing: 8) {
            ForEach(engine.availableLenses) { lens in
                let isSelected = engine.activeLens == lens
                Button {
                    engine.selectLens(lens)
                } label: {
                    Text(lens.label)
                        .font(.caption2.monospacedDigit().weight(isSelected ? .bold : .medium))
                        .foregroundColor(isSelected ? .black : .white.opacity(0.8))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? hasselbladOrange : Color.white.opacity(0.10),
                            in: Capsule()
                        )
                }
            }

            Spacer()

            // Live telemetry readout
            Text("f/\(String(format: "%.1f", engine.currentAperture))  \(formatShutterShort(engine.currentShutter))  ISO \(engine.currentISO)")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.white.opacity(0.65))
        }
    }

    // MARK: - Film / 3D LUT Strip

    private var presetStrip: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(engine.allPresets) { preset in
                        let selected = engine.selectedPreset == preset
                        Button {
                            engine.selectedPreset = preset
                        } label: {
                            VStack(spacing: 2) {
                                Text(preset.shortCode)
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(selected ? hasselbladOrange : .white)
                                Text(preset.title)
                                    .font(.system(size: 10))
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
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

            // LUT / Filter intensity slider
            HStack(spacing: 8) {
                Text("滤镜强度")
                    .font(.caption2)
                    .foregroundColor(.gray)
                Slider(value: $engine.presetIntensity, in: 0...1)
                    .tint(hasselbladOrange)
                Text("\(Int(engine.presetIntensity * 100))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 34, alignment: .trailing)
            }
        }
    }

    // MARK: - Pro Manual Parameters Bar

    private var manualControlBar: some View {
        HStack(spacing: 6) {
            ForEach(ManualControlType.allCases) { item in
                let isSelected = selectedControl == item
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedControl = isSelected ? nil : item
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(item.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundColor(isSelected ? hasselbladOrange : .white.opacity(0.85))
                        Text(manualValueLabel(for: item))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func manualSliderPanel(for control: ManualControlType) -> some View {
        HStack(spacing: 10) {
            switch control {
            case .ev:
                Slider(
                    value: Binding(
                        get: { Double(engine.evBias) },
                        set: { engine.setExposureBias(Float($0)) }
                    ),
                    in: -2.5...2.5,
                    step: 0.1
                )
                .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }

            case .iso:
                Slider(
                    value: Binding(
                        get: { Double(engine.isoValue) },
                        set: { engine.setManualISOAndShutter(iso: Float($0), shutter: engine.shutterSeconds) }
                    ),
                    in: Double(engine.minISO)...Double(engine.maxISO)
                )
                .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }

            case .shutter:
                Slider(
                    value: Binding(
                        get: { log2(max(engine.shutterSeconds, 1.0 / 8000.0)) },
                        set: { engine.setManualISOAndShutter(iso: engine.isoValue, shutter: pow(2.0, $0)) }
                    ),
                    in: log2(engine.minShutter)...log2(engine.maxShutter)
                )
                .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoExposure() }

            case .whiteBalance:
                Slider(
                    value: Binding(
                        get: { Double(engine.kelvinWB) },
                        set: { engine.setManualWhiteBalance(kelvin: Float($0)) }
                    ),
                    in: 2500...8500,
                    step: 100
                )
                .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoWB() }

            case .focus:
                Slider(
                    value: Binding(
                        get: { Double(engine.focusPosition) },
                        set: { engine.setManualFocus(Float($0)) }
                    ),
                    in: 0.0...1.0
                )
                .tint(hasselbladOrange)
                autoResetButton { engine.resetAutoFocus() }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    private func autoResetButton(action: @escaping () -> Void) -> some View {
        Button("AUTO", action: action)
            .font(.caption2.weight(.bold))
            .foregroundColor(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.85), in: Capsule())
    }

    // MARK: - Bottom Shutter Deck

    private var bottomShutterDeck: some View {
        HStack {
            // Thumbnail preview button
            Button {
                if engine.lastCapturedImage != nil {
                    showPreviewSheet = true
                }
            } label: {
                Group {
                    if let thumb = engine.lastCapturedImage {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.white.opacity(0.08)
                            .overlay(Image(systemName: "photo").foregroundColor(.gray))
                    }
                }
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.25), lineWidth: 1))
            }

            Spacer()

            // Iconic Hasselblad metallic orange shutter button
            Button {
                engine.capturePhoto()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.85), lineWidth: 3)
                        .frame(width: 72, height: 72)
                    Circle()
                        .fill(hasselbladOrange)
                        .frame(width: 58, height: 58)
                        .scaleEffect(engine.isCapturing ? 0.88 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: engine.isCapturing)
                }
            }
            .disabled(engine.isCapturing)

            Spacer()

            // Quick body badge / symmetry spacer
            VStack(spacing: 2) {
                Text("H")
                    .font(.headline.weight(.bold))
                    .foregroundColor(hasselbladOrange)
                Text("iOS")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.gray)
            }
            .frame(width: 50, height: 50)
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var permissionOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .font(.largeTitle)
                .foregroundColor(hasselbladOrange)
            Text("请在系统设置中开启相机权限")
                .font(.headline)
                .foregroundColor(.white)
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
        .background(Color.black.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Helpers

    private func manualValueLabel(for control: ManualControlType) -> String {
        switch control {
        case .ev:
            return String(format: "%+.1f", engine.evBias)
        case .iso:
            return engine.isAutoExposure ? "AUTO" : "\(Int(engine.isoValue))"
        case .shutter:
            return engine.isAutoExposure ? "AUTO" : formatShutterShort(engine.shutterSeconds)
        case .whiteBalance:
            return engine.isAutoWB ? "AUTO" : "\(Int(engine.kelvinWB))K"
        case .focus:
            return engine.isAutoFocus ? "AF" : String(format: "%.2f", engine.focusPosition)
        }
    }

    private func formatShutterShort(_ sec: Double) -> String {
        if sec >= 1.0 { return String(format: "%.1fs", sec) }
        guard sec > 0 else { return "AUTO" }
        return "1/\(max(1, Int(round(1.0 / sec))))"
    }
}

// MARK: - Overlays

struct GridOverlay: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 1...2 {
            let x = rect.width * CGFloat(i) / 3.0
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))

            let y = rect.height * CGFloat(i) / 3.0
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y))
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
            // Fixed center reference ticks
            HStack(spacing: 42) {
                Rectangle().fill(Color.white.opacity(0.55)).frame(width: 14, height: 1)
                Rectangle().fill(Color.white.opacity(0.55)).frame(width: 14, height: 1)
            }
            // Rotating horizon line
            Rectangle()
                .fill(isLevel ? accent : Color.white.opacity(0.85))
                .frame(width: 36, height: isLevel ? 2.0 : 1.2)
                .rotationEffect(.degrees(-rollDegrees))
        }
        .allowsHitTesting(false)
    }
}
