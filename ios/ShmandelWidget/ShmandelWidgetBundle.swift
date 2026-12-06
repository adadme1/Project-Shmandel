import SwiftUI
import WidgetKit

@main
struct ShmandelWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShmandelWidget()
        ShmandelPolaroidWidget()
        ShmandelLockWidget()
    }
}
