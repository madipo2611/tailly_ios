import SwiftUI
import UIKit

extension Blobmoji {
    static func inlineImage(
        for definition: BlobmojiDefinition,
        size: CGFloat = 20
    ) -> UIImage? {
        guard let image = UIImage(named: definition.imageName),
              let cgImage = image.cgImage,
              cgImage.width > 0,
              cgImage.height > 0 else {
            return nil
        }
        let scale = CGFloat(cgImage.width) / size
        return UIImage(
            cgImage: cgImage,
            scale: scale,
            orientation: image.imageOrientation
        )
    }
}

struct BlobmojiText: View {
    let text: String

    var body: some View {
        renderedText
    }

    private var renderedText: Text {
        Blobmoji.segments(in: text).reduce(Text("")) { partial, segment in
            switch segment {
            case .text(let value):
                return partial + Text(value)
            case .emoji(let definition):
                if let image = Blobmoji.inlineImage(for: definition) {
                    return partial + Text(Image(uiImage: image))
                }
                return partial + Text(definition.shortcode)
            }
        }
    }
}

struct BlobmojiImage: View {
    let definition: BlobmojiDefinition
    let size: CGFloat

    var body: some View {
        if let image = UIImage(named: definition.imageName) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityLabel(definition.label)
        } else {
            Text(definition.shortcode)
                .font(.system(size: max(8, size * 0.55), weight: .semibold))
                .frame(width: size, height: size)
                .accessibilityLabel(definition.label)
        }
    }
}

struct BlobmojiPickerInline: View {
    @Binding var text: String

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Blobmoji.definitions) { definition in
                    Button {
                        text = Blobmoji.appending(definition.shortcode, to: text)
                    } label: {
                        BlobmojiImage(definition: definition, size: 28)
                            .frame(width: 48, height: 48)
                            .background(
                                Color.white.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(definition.label)
                }
            }
            .padding(10)
        }
        .frame(maxHeight: 220)
        .background(
            TaillyTheme.cardSoft,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(TaillyTheme.accent.opacity(0.25), lineWidth: 1)
        )
    }
}

struct BlobmojiPickerToggle: View {
    let isExpanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isExpanded {
                    Text("×")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(TaillyTheme.accent)
                } else if let first = Blobmoji.definitions.first {
                    BlobmojiImage(definition: first, size: 24)
                }
            }
            .frame(width: 36, height: 42)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Скрыть Blobmoji" : "Выбрать Blobmoji")
    }
}
