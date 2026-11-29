import SwiftUI

// Pick which part of the photo shows on the round watch face: drag to move, pinch to zoom
struct PhotoFaceEditor: View {
    let photo: UIImage
    let send: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private let side: CGFloat = 300
    private let outputSide: CGFloat = 466

    // The photo fills the circle at scale 1
    private var baseScale: CGFloat { max(side / photo.size.width, side / photo.size.height) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                ZStack {
                    // The parts that will be cut off, faded
                    photoLayer.opacity(0.3)
                    ZStack {
                        photoLayer
                        Text(Date(), style: .time)
                            .font(.system(size: 44, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(radius: 3)
                            .offset(y: -side * 0.22)
                            .allowsHitTesting(false)
                    }
                    .frame(width: side, height: side)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 2))
                }
                .frame(maxWidth: .infinity)
                .frame(height: side + 160)
                .clipped()
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            offset = CGSize(width: lastOffset.width + value.translation.width, height: lastOffset.height + value.translation.height)
                        }
                        .onEnded { _ in offset = clamped(offset); lastOffset = offset }
                        .simultaneously(with: MagnifyGesture()
                            .onChanged { value in scale = max(1, min(6, lastScale * value.magnification)) }
                            .onEnded { _ in lastScale = scale; offset = clamped(offset); lastOffset = offset })
                )
                .animation(.spring(duration: 0.25), value: lastOffset)

                Text(L("Drag to move, pinch to zoom", "Sürükleyerek kaydır, iki parmakla yakınlaştır"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background(Color.black)
            .navigationTitle(L("Photo watch face", "Fotoğraftan kadran"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel", "Vazgeç")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Send", "Gönder")) {
                        send(render())
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var photoLayer: some View {
        Image(uiImage: photo)
            .resizable()
            .frame(width: photo.size.width * baseScale * scale, height: photo.size.height * baseScale * scale)
            .offset(offset)
            .frame(width: side, height: side)
    }

    // Keeps the photo covering the whole circle
    private func clamped(_ value: CGSize) -> CGSize {
        let w = photo.size.width * baseScale * scale, h = photo.size.height * baseScale * scale
        let maxX = max(0, (w - side) / 2), maxY = max(0, (h - side) / 2)
        return CGSize(width: min(maxX, max(-maxX, value.width)), height: min(maxY, max(-maxY, value.height)))
    }

    // The visible square at the watch's size
    private func render() -> UIImage {
        let k = outputSide / side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: outputSide, height: outputSide), format: format).image { _ in
            let w = photo.size.width * baseScale * scale * k, h = photo.size.height * baseScale * scale * k
            let x = outputSide / 2 + offset.width * k - w / 2, y = outputSide / 2 + offset.height * k - h / 2
            photo.draw(in: CGRect(x: x, y: y, width: w, height: h))
        }
    }
}
