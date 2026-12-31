import SwiftUI

private let collapseSeconds: UInt64 = 4

private enum PreviewPill {
    case zoom
    case scene
}

private struct PillItem: Identifiable {
    let id: UUID
    let name: String
    let selected: Bool
}

private struct PillView: View {
    @Environment(\.virlTheme) private var theme
    let label: String
    let accessibilityName: LocalizedStringKey
    let items: [PillItem]
    let expanded: Bool
    let big: Bool
    let itemWidth: CGFloat
    let maximumWidth: CGFloat
    let onExpand: () -> Void
    let onSelect: (UUID) -> Void
    var onLongPress: ((UUID) -> Void)?

    private func height() -> CGFloat {
        big ? 38 : 26
    }

    private func font() -> Font {
        .system(size: big ? 15 : 11, weight: .semibold)
    }

    private func width() -> CGFloat {
        min(big ? itemWidth * 1.3 : itemWidth, maximumWidth / CGFloat(max(items.count, 1)))
    }

    private func itemView(item: PillItem) -> some View {
        Text(item.name)
            .font(font())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(width: width(), height: height())
            .background(Capsule().fill(item.selected ? theme.colors().accentStrong : .clear))
            .frame(height: 44)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect(item.id)
            }
            .onLongPressGesture {
                onLongPress?(item.id)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(item.selected ? [.isButton, .isSelected] : .isButton)
    }

    private func collapsedView() -> some View {
        Text(label)
            .font(font())
            .lineLimit(1)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(minWidth: 36, maxWidth: 110)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: height())
            .background(Capsule().fill(.black.opacity(0.35)))
            .frame(height: 44)
            .contentShape(Rectangle())
            .onTapGesture {
                onExpand()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityName)
            .accessibilityValue(label)
            .accessibilityAddTraits(.isButton)
    }

    var body: some View {
        if expanded {
            HStack(spacing: 0) {
                ForEach(items) { item in
                    itemView(item: item)
                }
            }
            .background {
                Capsule()
                    .fill(.black.opacity(0.5))
                    .frame(height: height())
            }
        } else {
            collapsedView()
        }
    }
}

private struct ZoomPillView: View {
    let model: Model
    @ObservedObject var zoom: Zoom
    @ObservedObject var level: ZoomLevel
    let expanded: Bool
    let big: Bool
    let width: CGFloat
    let onExpand: () -> Void
    let onSelected: () -> Void

    private func isFront() -> Bool {
        model.cameraPosition == .front
    }

    private func items() -> [PillItem] {
        let presets = isFront() ? zoom.frontZoomPresets : zoom.backZoomPresets
        let selectedId = isFront() ? zoom.frontPresetId : zoom.backPresetId
        return presets.map { PillItem(id: $0.id, name: $0.name, selected: $0.id == selectedId) }
    }

    private func label() -> String {
        let text = level.statusText()
        return "\(text.hasSuffix(".0") ? String(text.dropLast(2)) : text)x"
    }

    var body: some View {
        let items = items()
        if !items.isEmpty {
            PillView(label: label(),
                     accessibilityName: "Zoom",
                     items: items,
                     expanded: expanded,
                     big: big,
                     itemWidth: 38,
                     maximumWidth: width,
                     onExpand: onExpand,
                     onSelect: { id in
                         model.setZoomPreset(id: id)
                         onSelected()
                     })
        }
    }
}

private struct ScenePillView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var sceneSelector: SceneSelector
    let expanded: Bool
    let big: Bool
    let width: CGFloat
    let onExpand: () -> Void
    let onSelected: () -> Void

    private func items() -> [PillItem] {
        model.enabledScenes.enumerated().map { index, scene in
            PillItem(id: scene.id, name: scene.name, selected: index == sceneSelector.sceneIndex)
        }
    }

    private func select(id: UUID) {
        if let index = model.enabledScenes.firstIndex(where: { $0.id == id }) {
            sceneSelector.sceneIndex = index
        }
        onSelected()
    }

    private func showSettings(id: UUID) {
        if let scene = model.enabledScenes.first(where: { $0.id == id }) {
            model.showSceneSettings(scene: scene)
        }
    }

    var body: some View {
        let items = items()
        ZStack {
            if items.count > 1 {
                PillView(label: items.first(where: \.selected)?.name ?? items[0].name,
                         accessibilityName: "Scene",
                         items: items,
                         expanded: expanded,
                         big: big,
                         itemWidth: 62,
                         maximumWidth: width,
                         onExpand: onExpand,
                         onSelect: select,
                         onLongPress: showSettings)
            }
        }
        .onChange(of: sceneSelector.sceneIndex) { index in
            if index < model.enabledScenes.count {
                model.selectScene(id: model.enabledScenes[index].id)
            }
        }
    }
}

struct VirlPreviewPillsView: View {
    let model: Model
    @ObservedObject var database: Database
    @ObservedObject var show: SettingsShow
    @ObservedObject var zoom: Zoom
    let width: CGFloat
    var allowZoom = true
    let isFullscreen: Bool
    @State private var expanded: PreviewPill?
    @State private var uses = 0

    private func expand(_ pill: PreviewPill) {
        uses += 1
        withAnimation(.easeOut(duration: 0.18)) {
            expanded = pill
        }
    }

    private func used() {
        uses += 1
    }

    private func collapseLater() async {
        guard expanded != nil else {
            return
        }
        try? await Task.sleep(nanoseconds: collapseSeconds * 1_000_000_000)
        guard !Task.isCancelled else {
            return
        }
        withAnimation(.easeOut(duration: 0.18)) {
            expanded = nil
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if allowZoom, show.zoomPresets, zoom.hasZoom, expanded != .scene {
                ZoomPillView(model: model,
                             zoom: zoom,
                             level: zoom.level,
                             expanded: expanded == .zoom,
                             big: database.bigButtons,
                             width: max(width - 40, 1),
                             onExpand: { expand(.zoom) },
                             onSelected: used)
            }
            ScenePillView(sceneSelector: model.sceneSelector,
                          expanded: expanded == .scene,
                          big: database.bigButtons,
                          width: max(width - 40, 1),
                          onExpand: { expand(.scene) },
                          onSelected: used)
                .opacity(expanded == .zoom ? 0 : 1)
                .frame(width: expanded == .zoom ? 0 : nil)
                .allowsHitTesting(expanded != .zoom)
            if !isFullscreen, expanded == nil {
                VirlFullscreenButtonView(model: model, isOn: false, big: database.bigButtons)
            }
        }
        .task(id: uses) {
            await collapseLater()
        }
    }
}
