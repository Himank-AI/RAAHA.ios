import SwiftUI

// MARK: - Place Image Style

enum PlaceImageStyle {
    case thumbnail(size: CGFloat)
    case hero(height: CGFloat)
    case custom(width: CGFloat?, height: CGFloat, cornerRadius: CGFloat)

    var height: CGFloat {
        switch self {
        case .thumbnail(let size): return size
        case .hero(let height): return height
        case .custom(_, let height, _): return height
        }
    }

    var width: CGFloat? {
        switch self {
        case .thumbnail(let size): return size
        case .hero: return nil
        case .custom(let width, _, _): return width
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .thumbnail: return 14
        case .hero: return 0 // parent container clips
        case .custom(_, _, let radius): return radius
        }
    }
}

// MARK: - Place Image View (Uncached Proxy Hero Support + Offline Asset/Glyph Fallback)

/// Renders bundled assets from `Assets.xcassets`, streams uncached Google Places hero photos inside
/// `PlaceDetailView` under Strategy P2, or displays a RAAHA category glyph placeholder.
struct PlaceImageView: View {
    let place: ExplorePlace
    let style: PlaceImageStyle

    @Environment(AppDependencies.self) private var dependencies: AppDependencies?
    @State private var remoteImage: UIImage?

    init(place: ExplorePlace, style: PlaceImageStyle) {
        self.place = place
        self.style = style
    }

    private var remoteHeroPhotoReference: String? {
        guard case .hero = style,
              place.source == .googlePlaces,
              let ref = place.photoReference else {
            return nil
        }
        return ref
    }

    var body: some View {
        Group {
            if let assetName = place.localAssetImageName {
                Image(assetName)
                    .resizable()
                    .scaledToFill()
            } else if let remoteImage {
                Image(uiImage: remoteImage)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholderView
            }
        }
        .frame(width: style.width, height: style.height)
        .clipped()
        .modifier(PlaceImageClipModifier(style: style))
        .task(id: remoteHeroPhotoReference) {
            guard let ref = remoteHeroPhotoReference,
                  let loader = dependencies?.placesPhotoLoader else {
                remoteImage = nil
                return
            }
            remoteImage = await loader.loadImage(
                photoReference: ref,
                maxWidthPx: 900,
                photoToken: place.photoToken
            )
        }
    }

    @ViewBuilder
    private func categoryGlyph(size: CGFloat, weight: Font.Weight) -> some View {
        if place.symbolName == "icon_pin" {
            IconPin(size: size)
        } else {
            Image(systemName: place.symbolName)
                .font(.system(size: size, weight: weight))
        }
    }

    // MARK: - Polished Placeholder

    private var placeholderView: some View {
        ZStack {
            switch style {
            case .thumbnail:
                Circle()
                    .fill(Theme.surfaceElevated)
                    .overlay {
                        categoryGlyph(size: 22, weight: .medium)
                            .foregroundStyle(Theme.accentMuted)
                    }

            case .hero, .custom:
                LinearGradient.raahaHero
                    .overlay {
                        VStack(spacing: 8) {
                            categoryGlyph(size: 52, weight: .light)
                                .foregroundStyle(Theme.accentMuted)

                            Text(place.name)
                                .font(.raahaHeadline)
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                                .lineLimit(1)
                        }
                    }
            }
        }
        .frame(width: style.width, height: style.height)
    }
}

private struct PlaceImageClipModifier: ViewModifier {
    let style: PlaceImageStyle

    func body(content: Content) -> some View {
        switch style {
        case .thumbnail:
            content.clipShape(Circle())
        case .hero:
            content
        case .custom(_, _, let radius):
            content.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}
