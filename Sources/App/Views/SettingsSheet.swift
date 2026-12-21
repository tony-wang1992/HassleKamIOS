import SwiftUI

/// Comprehensive Settings sheet featuring:
/// - 11 Official App Icons Switcher (默认 + 10 Noel editions)
/// - Photo Storage Location (App 内存储 / 本机相册)
/// - Body & Viewfinder options (X2D II Moss Green/Obsidian, Grid, Horizon Level, AI HDR)
/// - Interaction & Ceremony (Mechanical sound, Haptics, AI Volume Keys, Double Exposure Blend, Boot Animation Replay)
/// - 3D `.cube` LUT Management (batch import up to 10, delete)
/// - Credits & Attribution
struct SettingsSheet: View {
    @ObservedObject var engine: CameraEngine
    let onImportLUT: () -> Void
    let onReplayX2DBoot: () -> Void

    @Environment(\.dismiss) private var dismiss
    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.2"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "78"
    }

    private let iconColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            List {
                // 11 Official App Icons Switcher
                Section {
                    LazyVGrid(columns: iconColumns, spacing: 14) {
                        ForEach(AppIconOption.allCases) { option in
                            let selected = engine.activeIcon == option
                            Button {
                                engine.setAppIcon(option)
                            } label: {
                                VStack(spacing: 6) {
                                    ZStack(alignment: .topTrailing) {
                                        Image(option.previewAssetName)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 60, height: 60)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .stroke(selected ? orange : Color.white.opacity(0.14), lineWidth: selected ? 2.4 : 0.8)
                                            )
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 16))
                                                .foregroundColor(orange)
                                                .background(Circle().fill(Color.black))
                                                .offset(x: 5, y: -5)
                                        }
                                    }
                                    Text(option.title)
                                        .font(.caption2.weight(selected ? .bold : .regular))
                                        .foregroundColor(selected ? gold : .primary)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("应用图标（11 款 · Noel 限定）")
                } footer: {
                    Text("点击任意图标即可切换 iPhone 主屏幕图标（默认 + 10 款圣诞限定款）。")
                }

                // Photo Storage Location
                Section {
                    Picker("存储位置", selection: $engine.photoStorageLocation) {
                        ForEach(PhotoStorageLocation.allCases) { location in
                            Text(location.title).tag(location)
                        }
                    }
                } header: {
                    Text("照片存储")
                } footer: {
                    if !engine.inAppPhotos.isEmpty {
                        Text("\(engine.photoStorageLocation.descriptionText)。当前 App 内已保存 \(engine.inAppPhotos.count) 张照片。")
                    } else {
                        Text(engine.photoStorageLocation.descriptionText)
                    }
                }

                // Body & Viewfinder
                Section {
                    Picker("拍摄方向", selection: $engine.orientationMode) {
                        ForEach(ShootingOrientationMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Picker("X2D II 机身配色", selection: $engine.x2dTheme) {
                        ForEach(X2DBodyTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    Picker("X2D II 默认画幅", selection: $engine.x2dAspect) {
                        ForEach(X2DAspectRatio.allCases) { ratio in
                            Text(ratio.rawValue).tag(ratio)
                        }
                    }
                    Picker("构图辅助网格", selection: $engine.gridStyle) {
                        ForEach(GridStyle.allCases) { g in
                            Text(g.rawValue).tag(g)
                        }
                    }
                    Toggle("60 Hz 电子水平仪", isOn: $engine.showLevel)
                    Toggle("LUNA.4I AI HDR 常驻", isOn: $engine.aiHDREnabled)
                    Toggle("夜景 ART 光轨叠加模式", isOn: $engine.nightArtLightTrails)
                } header: {
                    Text("机身与取景")
                } footer: {
                    Text("旋转手机或点击取景界面工具栏的横屏图标即可切换横竖屏拍摄（即使系统开启竖排方向锁定也可一键切换）。")
                }

                // Interaction & Ceremony
                Section {
                    Toggle("机械快门 / 对焦 / 定时音效", isOn: $engine.soundEnabled)
                    Toggle("触感震动反馈", isOn: $engine.hapticsEnabled)
                    Toggle("AI 音量按键（+光圈 / -拍照）", isOn: $engine.aiKeysEnabled)
                    Picker("倒计时快门", selection: $engine.selfTimer) {
                        ForEach(SelfTimerOption.allCases) { t in
                            Text(t.label).tag(t)
                        }
                    }
                    Picker("双重曝光混合模式", selection: $engine.doubleExposureBlend) {
                        ForEach(DoubleExposureBlend.allCases) { b in
                            Text(b.rawValue).tag(b)
                        }
                    }
                    Button {
                        onReplayX2DBoot()
                    } label: {
                        Label("重播 X2D II 开机光影动画", systemImage: "sparkles")
                            .foregroundColor(gold)
                    }
                } header: {
                    Text("仪式感与交互")
                } footer: {
                    Text("每次冷启动 App 都会自动播放 X2D II 开机光影动画；长按快门键或点击上方按钮可随时重播。")
                }

                // 3D LUT Management
                Section {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            onImportLUT()
                        }
                    } label: {
                        Label("导入 .cube 3D LUT（单次最多 10 个）", systemImage: "cube.transparent")
                            .foregroundColor(orange)
                    }

                    if engine.customPresets.isEmpty {
                        Text("暂无已导入的自定义 3D LUT")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(engine.customPresets) { preset in
                            HStack {
                                Image(systemName: "cube.fill").foregroundColor(orange)
                                Text(preset.title).font(.subheadline)
                                Spacer()
                                Button(role: .destructive) {
                                    engine.deleteCustomLUT(preset)
                                } label: {
                                    Image(systemName: "trash").font(.caption)
                                }
                            }
                        }
                    }
                } header: {
                    Text("3D LUT 色彩管理")
                }

                // Widgets Guide
                Section("桌面小部件（6 款）") {
                    Text("返回主屏幕长按空白处 → 点击左上角「+」→ 搜索「Hassle Kam」即可添加：\n• XPAN 胶片条（深色 / 浅色）\n• 快捷栏 XPAN / X2D II / PANO / NIGHT（深色 / 浅色）\n• 快门拨盘与色彩直达（深色 / 浅色）")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineSpacing(4)
                }

                // Credits
                Section("关于与致谢") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hassle Kam 8.0 Noel CN · iOS 原生重构版")
                            .font(.subheadline.weight(.semibold))
                        Text("版本：v\(appVersion) (Build \(buildNumber)) · SwiftUI + Metal + CoreImage + Vision + WidgetKit")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("原作者 / 设计：Yume. System · Đỗ Đạt\n中文版参考：Bai-2008/Hassle-Kam-CN\n说明：Hasselblad、XPAN、X2D 等名称与标识归各自权利人所有，本项目为非官方学习与个人摄影工具重构。")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("相机设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(orange)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
