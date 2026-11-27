import SwiftUI

public struct SettingsView: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        SettingsPanelView()
    }

    public func updateNSView(_ nsView: NSView, context: Context) {}
}
