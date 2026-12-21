import SwiftUI

struct PhotoPreviewSheet: View {
    let image: UIImage
    let meta: CapturedPhotoMeta?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .padding(.horizontal, 12)

                    if let meta = meta {
                        VStack(spacing: 4) {
                            Text("\(meta.bodyMode.rawValue) · \(meta.bodyMode.subtitle)")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Color(red: 1.0, green: 0.416, blue: 0.0))
                            Text(meta.exifLine)
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.white.opacity(0.85))
                            Text("色彩预设：\(meta.presetName)")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                        .padding(.bottom, 8)
                    }
                }
            }
            .navigationTitle("成片预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(.white)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(
                        item: Image(uiImage: image),
                        preview: SharePreview("Hassle Kam Photo", image: Image(uiImage: image))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(Color(red: 1.0, green: 0.416, blue: 0.0))
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
