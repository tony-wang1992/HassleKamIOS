import SwiftUI
import Photos
import UIKit

/// Gallery sheet opened from the bottom-left photo storage icon.
/// - In `.inApp` mode: browses & edits (deletes) only sandbox-stored photos without touching `PHPhotoLibrary`.
/// - In `.systemAlbum` mode: browses & edits (deletes) system album photos via `PHAssetChangeRequest.deleteAssets`.
struct PhotoGallerySheet: View {
    enum GalleryTab: String, CaseIterable, Identifiable {
        case systemAlbum = "systemAlbum"
        case inApp = "inApp"

        var id: String { rawValue }
    }

    @ObservedObject var engine: CameraEngine
    @ObservedObject var systemLibrary: SystemPhotoLibraryManager

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var activeTab: GalleryTab
    @State private var isEditing: Bool = false
    @State private var selectedSystemIDs: Set<String> = []
    @State private var selectedInAppIDs: Set<UUID> = []
    @State private var selectedSystemItem: SystemPhotoItem? = nil
    @State private var selectedInAppRecord: StoredPhotoRecord? = nil
    @State private var showInAppBatchDeleteConfirm: Bool = false

    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)

    private var gridColumns: [GridItem] {
        let count = (verticalSizeClass == .compact) ? 5 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 3), count: count)
    }

    init(engine: CameraEngine, systemLibrary: SystemPhotoLibraryManager) {
        self.engine = engine
        self.systemLibrary = systemLibrary
        let initial: GalleryTab = engine.photoStorageLocation == .systemAlbum ? .systemAlbum : .inApp
        self._activeTab = State(initialValue: initial)
    }

    private var showTabSwitcher: Bool {
        engine.photoStorageLocation == .systemAlbum && !engine.inAppPhotos.isEmpty
    }

    private var currentHasItems: Bool {
        switch activeTab {
        case .systemAlbum: return !systemLibrary.items.isEmpty
        case .inApp: return !engine.inAppPhotos.isEmpty
        }
    }

    private var selectedCount: Int {
        switch activeTab {
        case .systemAlbum: return selectedSystemIDs.count
        case .inApp: return selectedInAppIDs.count
        }
    }

    private var allSelected: Bool {
        switch activeTab {
        case .systemAlbum:
            return !systemLibrary.items.isEmpty && selectedSystemIDs.count == systemLibrary.items.count
        case .inApp:
            return !engine.inAppPhotos.isEmpty && selectedInAppIDs.count == engine.inAppPhotos.count
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if showTabSwitcher {
                    Picker("图库来源", selection: $activeTab) {
                        Text("本机相册").tag(GalleryTab.systemAlbum)
                        Text("App 内 (\(engine.inAppPhotos.count))").tag(GalleryTab.inApp)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                Group {
                    switch activeTab {
                    case .systemAlbum:
                        systemAlbumContent
                    case .inApp:
                        inAppAlbumContent
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if isEditing && currentHasItems {
                    editBottomBar
                }
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(activeTab == .systemAlbum ? "本机相册" : "App 内相册")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(orange)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if currentHasItems {
                        Button(isEditing ? "取消" : "编辑") {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                isEditing.toggle()
                                if !isEditing {
                                    selectedSystemIDs.removeAll()
                                    selectedInAppIDs.removeAll()
                                }
                            }
                        }
                        .foregroundColor(isEditing ? .white : orange)
                    }
                }
            }
            .onAppear {
                if activeTab == .systemAlbum {
                    systemLibrary.requestAccessAndLoad()
                }
            }
            .onChange(of: activeTab) { newTab in
                isEditing = false
                selectedSystemIDs.removeAll()
                selectedInAppIDs.removeAll()
                if newTab == .systemAlbum {
                    systemLibrary.requestAccessAndLoad()
                }
            }
            .sheet(item: $selectedSystemItem) { item in
                SystemPhotoDetailSheet(
                    item: item,
                    systemLibrary: systemLibrary,
                    onDeleted: {
                        engine.refreshLatestThumbnailForCurrentStorage()
                        engine.showBanner("已从本机相册删除")
                    }
                )
            }
            .sheet(item: $selectedInAppRecord) { record in
                if let fullImage = AppPhotoStore.shared.loadFullImage(for: record) {
                    let baseImage = AppPhotoStore.shared.loadBaseImage(for: record) ?? fullImage
                    let videoURL = AppPhotoStore.shared.videoURL(for: record)
                    PhotoPreviewSheet(
                        engine: engine,
                        initialImage: fullImage,
                        baseImage: baseImage,
                        videoURL: videoURL,
                        meta: record.meta,
                        record: record,
                        onDelete: {
                            engine.deleteInAppPhotos(ids: [record.id])
                        },
                        onExportToSystemAlbum: {
                            engine.exportInAppPhotoToSystemAlbum(record)
                        }
                    )
                }
            }
            .confirmationDialog(
                "确定删除所选的 \(selectedInAppIDs.count) 张 App 内照片？",
                isPresented: $showInAppBatchDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除 \(selectedInAppIDs.count) 张照片", role: .destructive) {
                    engine.deleteInAppPhotos(ids: selectedInAppIDs)
                    selectedInAppIDs.removeAll()
                    isEditing = false
                }
                Button("取消", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - System Album Grid

    @ViewBuilder
    private var systemAlbumContent: some View {
        switch systemLibrary.authorizationStatus {
        case .denied, .restricted:
            VStack(spacing: 14) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 40))
                    .foregroundColor(orange)
                Text("需要相册读写权限")
                    .font(.headline)
                    .foregroundColor(.white)
                Text("请在系统设置中开启「所有照片」或「选中的照片」访问权限，以浏览和删除本机相册照片。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
                Button("前往系统设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.black)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(orange, in: Capsule())
            }

        case .notDetermined:
            VStack(spacing: 12) {
                ProgressView()
                    .tint(orange)
                Text("正在请求相册访问权限...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

        default:
            VStack(spacing: 0) {
                if systemLibrary.authorizationStatus == .limited {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundColor(gold)
                        Text("已授权部分相册照片")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        Button("管理范围") {
                            systemLibrary.presentLimitedLibraryPicker()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(orange)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.08))
                }

                if systemLibrary.isLoading && systemLibrary.items.isEmpty {
                    Spacer()
                    ProgressView()
                        .tint(orange)
                    Spacer()
                } else if systemLibrary.items.isEmpty {
                    Spacer()
                    emptyStateView(
                        icon: "photo.stack",
                        title: "本机相册暂无照片",
                        subtitle: "拍摄的照片会保存到这里，并支持浏览与删除。"
                    )
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: gridColumns, spacing: 3) {
                            ForEach(systemLibrary.items) { item in
                                let selected = selectedSystemIDs.contains(item.id)
                                SystemPhotoGridCell(
                                    asset: item.asset,
                                    systemLibrary: systemLibrary,
                                    isEditing: isEditing,
                                    isSelected: selected
                                )
                                .onTapGesture {
                                    if isEditing {
                                        if selected {
                                            selectedSystemIDs.remove(item.id)
                                        } else {
                                            selectedSystemIDs.insert(item.id)
                                        }
                                    } else {
                                        selectedSystemItem = item
                                    }
                                }
                            }
                        }
                        .padding(3)
                    }
                }
            }
        }
    }

    // MARK: - In-App Album Grid

    @ViewBuilder
    private var inAppAlbumContent: some View {
        if engine.inAppPhotos.isEmpty {
            emptyStateView(
                icon: "folder.fill",
                title: "App 内相册暂无照片",
                subtitle: "当前为默认「App 内存储」模式，拍摄的照片不会主动写入系统相册。"
            )
        } else {
            ScrollView {
                LazyVGrid(columns: gridColumns, spacing: 3) {
                    ForEach(engine.inAppPhotos) { record in
                        let selected = selectedInAppIDs.contains(record.id)
                        InAppPhotoGridCell(
                            record: record,
                            isEditing: isEditing,
                            isSelected: selected
                        )
                        .onTapGesture {
                            if isEditing {
                                if selected {
                                    selectedInAppIDs.remove(record.id)
                                } else {
                                    selectedInAppIDs.insert(record.id)
                                }
                            } else {
                                selectedInAppRecord = record
                            }
                        }
                    }
                }
                .padding(3)
            }
        }
    }

    // MARK: - Shared UI

    private func emptyStateView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundColor(.white.opacity(0.35))
            Text(title)
                .font(.headline)
                .foregroundColor(.white.opacity(0.88))
            Text(subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
    }

    private var editBottomBar: some View {
        HStack {
            Button(allSelected ? "取消全选" : "全选") {
                if activeTab == .systemAlbum {
                    if allSelected {
                        selectedSystemIDs.removeAll()
                    } else {
                        selectedSystemIDs = Set(systemLibrary.items.map { $0.id })
                    }
                } else {
                    if allSelected {
                        selectedInAppIDs.removeAll()
                    } else {
                        selectedInAppIDs = Set(engine.inAppPhotos.map { $0.id })
                    }
                }
            }
            .font(.subheadline)
            .foregroundColor(gold)

            Spacer()

            Text("已选 \(selectedCount) 张")
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.white.opacity(0.85))

            Spacer()

            Button(role: .destructive) {
                if activeTab == .systemAlbum {
                    deleteSelectedSystemAssets()
                } else {
                    showInAppBatchDeleteConfirm = true
                }
            } label: {
                Label("删除", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(selectedCount == 0 ? .gray : .red)
            }
            .disabled(selectedCount == 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color(white: 0.1).ignoresSafeArea(edges: .bottom))
    }

    private func deleteSelectedSystemAssets() {
        let targets = systemLibrary.items
            .filter { selectedSystemIDs.contains($0.id) }
            .map { $0.asset }
        guard !targets.isEmpty else { return }
        let count = targets.count

        systemLibrary.deleteAssets(targets) { success, error in
            if success {
                selectedSystemIDs.removeAll()
                isEditing = false
                engine.refreshLatestThumbnailForCurrentStorage()
                engine.showBanner("已从本机相册删除 \(count) 张照片")
            } else if let error = error {
                engine.showBanner("删除取消或失败：\(error.localizedDescription)")
            }
        }
    }
}

// MARK: - Grid Cells

private struct SystemPhotoGridCell: View {
    let asset: PHAsset
    let systemLibrary: SystemPhotoLibraryManager
    let isEditing: Bool
    let isSelected: Bool

    @State private var thumbnail: UIImage? = nil
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                Color.white.opacity(0.08)

                if let image = thumbnail {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.width)
                        .clipped()
                }

                if asset.mediaSubtypes.contains(.photoLive) && !isEditing {
                    Text("LIVE")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65), in: Capsule())
                        .padding(5)
                }

                if isEditing {
                    selectionOverlay(isSelected: isSelected)
                }
            }
            .frame(width: geo.size.width, height: geo.size.width)
            .clipped()
            .onAppear {
                let scale = UIScreen.main.scale
                let target = CGSize(width: geo.size.width * scale, height: geo.size.width * scale)
                requestID = systemLibrary.requestThumbnail(for: asset, targetSize: target) { img in
                    self.thumbnail = img
                }
            }
            .onDisappear {
                if requestID != PHInvalidImageRequestID {
                    systemLibrary.cancelImageRequest(requestID)
                    requestID = PHInvalidImageRequestID
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct InAppPhotoGridCell: View {
    let record: StoredPhotoRecord
    let isEditing: Bool
    let isSelected: Bool

    @State private var thumbnail: UIImage? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                Color.white.opacity(0.08)

                if let image = thumbnail {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.width)
                        .clipped()
                }

                if !isEditing {
                    HStack(spacing: 3) {
                        if record.videoFilename != nil {
                            Text("LIVE")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.65), in: Capsule())
                        }
                        if record.rawFilename != nil {
                            Text("RAW")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color(red: 0.96, green: 0.81, blue: 0.55), in: Capsule())
                        }
                    }
                    .padding(5)
                }

                if isEditing {
                    selectionOverlay(isSelected: isSelected)
                }
            }
            .frame(width: geo.size.width, height: geo.size.width)
            .clipped()
            .onAppear {
                if thumbnail == nil {
                    DispatchQueue.global(qos: .userInitiated).async {
                        let loaded = AppPhotoStore.shared.loadThumbnail(for: record)
                        DispatchQueue.main.async {
                            self.thumbnail = loaded
                        }
                    }
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private func selectionOverlay(isSelected: Bool) -> some View {
    ZStack(alignment: .topTrailing) {
        Color.black.opacity(isSelected ? 0.35 : 0.08)
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 20))
            .foregroundColor(isSelected ? Color(red: 1.0, green: 0.416, blue: 0.0) : .white)
            .background(Circle().fill(isSelected ? Color.black : Color.black.opacity(0.35)))
            .padding(6)
    }
}

// MARK: - System Photo Detail Sheet

struct SystemPhotoDetailSheet: View {
    let item: SystemPhotoItem
    let systemLibrary: SystemPhotoLibraryManager
    let onDeleted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var fullImage: UIImage? = nil
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID
    @State private var isDeleting: Bool = false

    private let orange = Color(red: 1.0, green: 0.416, blue: 0.0)
    private let gold = Color(red: 0.96, green: 0.81, blue: 0.55)

    private var dateText: String {
        guard let date = item.asset.creationDate else { return "未知时间" }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        return fmt.string(from: date)
    }

    var body: some View {
        NavigationStack {
            Group {
                if verticalSizeClass == .compact {
                    HStack(spacing: 14) {
                        detailMediaArea
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        VStack(spacing: 12) {
                            Spacer()
                            detailInfoCard
                            detailShareButton
                            Spacer()
                        }
                        .frame(width: 240)
                    }
                } else {
                    VStack(spacing: 12) {
                        detailMediaArea
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        detailInfoCard
                        detailShareButton
                    }
                }
            }
            .padding()
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("相册照片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(role: .destructive) {
                        guard !isDeleting else { return }
                        isDeleting = true
                        systemLibrary.deleteAssets([item.asset]) { success, _ in
                            isDeleting = false
                            if success {
                                onDeleted()
                                dismiss()
                            }
                        }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                    .disabled(isDeleting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(orange)
                }
            }
            .onAppear {
                requestID = systemLibrary.requestFullImage(for: item.asset) { img in
                    self.fullImage = img
                }
            }
            .onDisappear {
                if requestID != PHInvalidImageRequestID {
                    systemLibrary.cancelImageRequest(requestID)
                    requestID = PHInvalidImageRequestID
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var detailMediaArea: some View {
        ZStack {
            Color.black
            if let image = fullImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
            } else {
                ProgressView()
                    .tint(orange)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var detailInfoCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(dateText)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.white.opacity(0.88))
                Text("\(item.asset.pixelWidth) × \(item.asset.pixelHeight)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(gold)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var detailShareButton: some View {
        if let image = fullImage {
            ShareLink(
                item: Image(uiImage: image),
                preview: SharePreview("Hassle Kam", image: Image(uiImage: image))
            ) {
                Label("分享照片", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(orange, in: Capsule())
            }
        }
    }
}
