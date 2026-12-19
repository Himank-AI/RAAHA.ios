import SwiftUI
import UIKit

/// Visible, legible attribution displayed inside the same visual container wherever
/// Google Places content appears without an accompanying Google Map.
///
/// Uses an official `"google_maps_logo"` asset if present in `Assets.xcassets`, falling
/// back to plain `"Google Maps"` attribution per Google Maps Platform branding guidelines.
struct GoogleMapsAttributionBadge: View {
    static let accessibilityLabelText = "Place data via Google Maps"

    var body: some View {
        HStack(spacing: 6) {
            if let logo = UIImage(named: "google_maps_logo") {
                Image(uiImage: logo)
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 15)
                    .accessibilityHidden(true)
                Text("Place data")
                    .font(.raahaCaption2)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text("Place data · Google Maps")
                    .font(.raahaCaption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.accessibilityLabelText)
    }
}
