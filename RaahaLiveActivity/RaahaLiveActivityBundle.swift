import SwiftUI
import WidgetKit

/// Entry point of the RaahaLiveActivity extension. It only holds the journey Live Activity.
@main
struct RaahaLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        RaahaJourneyLiveActivity()
    }
}
