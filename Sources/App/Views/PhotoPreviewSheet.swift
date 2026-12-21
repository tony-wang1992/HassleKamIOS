import SwiftUI
import AVKit

/// Full-resolution photo preview with:
/// - Interactive Live Art 3s video playback toggle
/// - Live switcher across all 10 Watermark / Noel Holiday frames
/// - Full EXIF metadata card
/// - Save framed copy & ShareLink
struct PhotoPreviewSheet: View {
    @ObservedObject var engine: CameraEngine
    let initialImage: UIImage
    let baseImage: UIImage
    let videoURL: URL?
    let meta: CapturedPhotoMeta?
    let record: StoredPhotoRecord?
    let onDelete: (() -> Void)?
    let onExportToSystemAlbum: (() -> Void)?

    @State private var displayedImage: UIImage
    @State private var selectedFrame: WatermarkStyle
    @State private var showingVideo: Bool = false
    @State private var showDeleteConfirm: Bool = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)

    init(
        engine: CameraEngine,
        initialImage: UIImage,
        baseImage: UIImage,
        videoURL: URL?,
        meta: CapturedPhotoMeta?,
        record: StoredPhotoRecord? = nil,
        onDelete: (() -> Void)? = nil,
        onExportToSystemAlbum: (() -> Void)? = nil
    ) {
        self.engine = engine
        self.initialImage = initialImage
        self.baseImage = baseImage
        self.videoURL = videoURL
        self.meta = meta
        self.record = record
        self.onDelete = onDelete
        self.onExportToSystemAlbum = onExportToSystemAlbum
        self._displayedImage = State(initialValue: initialImage)
        self._selectedFrame = State(initialValue: record?.watermarkStyle ?? engine.watermarkStyle)
    }

    var body: some View {
        NavigationStack {
            Group {
                if verticalSizeClass == .compact {
                    HStack(spacing: 12) {
                        mediaArea
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 10) {
                                liveArtToggle
                                frameAndExifSection
                                actionButtons
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(width: 280)
                    }
                } else {
                    VStack(spacing: 12) {
                        mediaArea
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        liveArtToggle
                        frameAndExifSection
                        actionButtons
                    }
                }
            }
            .padding()
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("成片预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if onDelete != nil {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(orange)
                }
            }
            .confirmationDialog("确定删除这张 App 内照片？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除照片", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }

    private var mediaArea: some View {
        ZStack {
            Color.black
            if showingVideo, let url = videoURL {
                VideoPlayer(player: AVPlayer(url: url))
            } else {
                Image(uiImage: displayedImage)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var liveArtToggle: some View {
        if videoURL != nil {
            Button {
                showingVideo.toggle()
            } label: {
                Label(showingVideo ? "查看静态成片" : "播放 Live Art 动态（3s）", systemImage: showingVideo ? "photo" : "livephoto.play")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(gold, in: Capsule())
            }
        }
    }

    @ViewBuilder
    private var frameAndExifSection: some View {
        if let meta = meta {
            VStack(alignment: .leading, spacing: 6) {
                Text("切换相框水印（10 款）")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WatermarkStyle.allCases) { style in
                            let active = selectedFrame == style
                            Button {
                                SoundAndHapticsManager.shared.tick()
                                selectedFrame = style
                                displayedImage = engine.pipeline.applyWatermark(to: baseImage, style: style, meta: meta)
                            } label: {
                                HStack(spacing: 4) {
                                    if style.isNoel {
                                        Image(systemName: "sparkles").font(.system(size: 9))
                                    }
                                    Text(style.title)
                                        .font(.caption2.weight(active ? .bold : .medium))
                                }
                                .foregroundColor(active ? .black : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(active ? (style.isNoel ? gold : orange) : Color.white.opacity(0.1), in: Capsule())
                            }
                        }
                    }
                }
            }

            // EXIF card
            VStack(spacing: 4) {
                HStack {
                    Text(meta.bodyMode.rawValue)
                        .font(.caption.weight(.bold))
                        .foregroundColor(orange)
                    Text("· \(meta.shootingMode.displayTitle)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(meta.resolutionLabel)
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(gold)
                }
                HStack {
                    Text(meta.exifLine)
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white.opacity(0.85))
                    Spacer()
                    Text(meta.presetName)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    engine.saveReFramedCopy(
                        displayedImage,
                        baseImage: baseImage,
                        meta: meta,
                        watermarkStyle: selectedFrame
                    )
                } label: {
                    Label("保存新副本", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }

                ShareLink(
                    item: Image(uiImage: displayedImage),
                    preview: SharePreview("Hassle Kam", image: Image(uiImage: displayedImage))
                ) {
                    Label("分享成片", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(orange, in: Capsule())
                }
            }

            if let onExportToSystemAlbum = onExportToSystemAlbum {
                Button {
                    onExportToSystemAlbum()
                } label: {
                    Label("存入本机相册", systemImage: "photo.on.rectangle.angled")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(gold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
            }
        }
    }
}
