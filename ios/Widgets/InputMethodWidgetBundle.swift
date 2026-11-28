import SwiftUI
import WidgetKit

@main
struct InputMethodWidgetBundle: WidgetBundle {
    var body: some Widget {
        InputMethodShortcutWidget()
    }
}

struct InputMethodShortcutWidget: Widget {
    private let kind = "InputMethodShortcuts"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShortcutTimelineProvider()) { entry in
            ShortcutWidgetView(entry: entry)
        }
        .configurationDisplayName("灵犀快捷入口")
        .description("快速打开灵犀设置与常用功能")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ShortcutEntry: TimelineEntry {
    let date: Date
    let shortcut: WidgetShortcut
}

struct ShortcutTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry {
        ShortcutEntry(date: Date(), shortcut: .openSettings)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) {
        completion(ShortcutEntry(date: Date(), shortcut: .openSettings))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        let entries = [
            ShortcutEntry(date: Date(), shortcut: .openSettings),
            ShortcutEntry(date: Date().addingTimeInterval(300), shortcut: .askAI),
            ShortcutEntry(date: Date().addingTimeInterval(600), shortcut: .privacyMode)
        ]
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct ShortcutWidgetView: View {
    let entry: ShortcutEntry

    var body: some View {
        Link(destination: entry.shortcut.deepLinkURL) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: entry.shortcut.symbolName)
                    .font(.title2)
                Text(entry.shortcut.title)
                    .font(.headline)
                Text(entry.shortcut.deepLinkSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding()
        }
    }
}

extension WidgetShortcut {
    var title: String {
        switch self {
        case .askAI: return "AI 助手"
        case .privacyMode: return "隐私模式"
        case .openSettings: return "灵犀设置"
        }
    }

    var symbolName: String {
        switch self {
        case .askAI: return "sparkles"
        case .privacyMode: return "hand.raised"
        case .openSettings: return "gearshape"
        }
    }

    var hotkeyAction: HotkeyAction {
        switch self {
        case .askAI: return .askAI
        case .privacyMode: return .privacyMode
        case .openSettings: return .switchPersona
        }
    }
}
