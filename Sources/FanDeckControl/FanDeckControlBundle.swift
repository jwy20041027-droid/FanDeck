import SwiftUI
import WidgetKit

@main
struct FanDeckControlBundle: WidgetBundle {
    var body: some Widget {
        FanControlWidget(preset: .follow)
        FanControlWidget(preset: .low)
        FanControlWidget(preset: .medium)
        FanControlWidget(preset: .high)
    }
}
