import SwiftUI
import WidgetKit

@main
struct InputMethodWidgetBundle: WidgetBundle {
    var body: some Widget {
        AIShortcutWidget()
        PrivacyShortcutWidget()
        SettingsShortcutWidget()
    }
}

/// 三个入口分别作为独立 Widget 暴露，用户可自行选择并固定，不再按时间轮换。
struct AIShortcutWidget: Widget {
    private let kind = "InputMethodAIShortcut"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShortcutTimelineProvider(shortcut: .askAI)) { entry in
            ShortcutWidgetView(entry: entry)
        }
        .configurationDisplayName("AI 助手")
        .description("固定打开灵犀 AI 与提供方设置")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PrivacyShortcutWidget: Widget {
    private let kind = "InputMethodPrivacyShortcut"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShortcutTimelineProvider(shortcut: .privacyMode)) { entry in
            ShortcutWidgetView(entry: entry)
        }
        .configurationDisplayName("隐私模式")
        .description("固定打开灵犀隐私与会话设置")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SettingsShortcutWidget: Widget {
    private let kind = "InputMethodSettingsShortcut"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShortcutTimelineProvider(shortcut: .openSettings)) { entry in
            ShortcutWidgetView(entry: entry)
        }
        .configurationDisplayName("灵犀设置")
        .description("固定打开灵犀设置首页")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ShortcutEntry: TimelineEntry {
    let date: Date
    let shortcut: WidgetShortcut
}

struct ShortcutTimelineProvider: TimelineProvider {
    let shortcut: WidgetShortcut

    func placeholder(in context: Context) -> ShortcutEntry {
        ShortcutEntry(date: Date(), shortcut: shortcut)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) {
        completion(ShortcutEntry(date: Date(), shortcut: shortcut))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        completion(Timeline(entries: [ShortcutEntry(date: Date(), shortcut: shortcut)], policy: .never))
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
                Spacer(minLength: 0)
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
}
