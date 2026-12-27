import WidgetKit
import SwiftUI

@main
struct AbfallkalenderWatchComplications: WidgetBundle {
    var body: some Widget {
        AbfallWatchComplicationWidget()
        AbfallWatchWeekComplicationWidget()
    }
}
