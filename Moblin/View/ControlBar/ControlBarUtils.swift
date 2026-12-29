import SwiftUI

extension View {
    func boardGrid() -> some View {
        padding(10)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
    }
}
