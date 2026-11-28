import Foundation

public struct Point: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Rect: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func contains(_ point: Point) -> Bool {
        point.x >= x && point.x <= x + width && point.y >= y && point.y <= y + height
    }

    public var center: Point {
        Point(x: x + width / 2, y: y + height / 2)
    }

    public func expandedBy(_ factor: Double) -> Rect {
        let newWidth = width * factor
        let newHeight = height * factor
        return Rect(
            x: center.x - newWidth / 2,
            y: center.y - newHeight / 2,
            width: newWidth,
            height: newHeight
        )
    }
}

public enum HotZone: Hashable, Sendable {
    case candidateBar
    case letter(String)
    case shift
    case delete
    case space
    case globe
    case keyboardEdgeLeft
    case keyboardEdgeRight
    case screenEdgeLeft
    case screenEdgeRight
    case selectionOverlay
}

public struct Hotzone: Sendable {
    public let zone: HotZone
    public let rect: Rect
    public let priority: Int

    public init(zone: HotZone, rect: Rect, priority: Int = 1) {
        self.zone = zone
        self.rect = rect
        self.priority = priority
    }
}

public struct HotzoneLayout: Sendable {
    public let name: String
    public let zones: [Hotzone]

    public init(name: String, zones: [Hotzone]) {
        self.name = name
        self.zones = zones
    }

    public func zone(at point: Point) -> HotZone? {
        zones
            .sorted { $0.priority > $1.priority }
            .first { $0.rect.contains(point) }?
            .zone
    }

    public func expanding(letter: String, factor: Double) -> HotzoneLayout {
        let updated = zones.map { hotzone -> Hotzone in
            if case .letter(let key) = hotzone.zone, key == letter {
                return Hotzone(zone: hotzone.zone, rect: hotzone.rect.expandedBy(factor), priority: hotzone.priority)
            }
            return hotzone
        }
        return HotzoneLayout(name: name, zones: updated)
    }

    public static let iPhonePortrait: HotzoneLayout = {
        var zones: [Hotzone] = [
            Hotzone(zone: .candidateBar, rect: Rect(x: 0, y: 0, width: 1, height: 0.08), priority: 5),
            Hotzone(zone: .shift, rect: Rect(x: 0, y: 0.44, width: 0.12, height: 0.14), priority: 2),
            Hotzone(zone: .delete, rect: Rect(x: 0.88, y: 0.44, width: 0.12, height: 0.14), priority: 2),
            Hotzone(zone: .globe, rect: Rect(x: 0, y: 0.60, width: 0.15, height: 0.16), priority: 2),
            Hotzone(zone: .space, rect: Rect(x: 0.16, y: 0.60, width: 0.68, height: 0.16), priority: 2),
            Hotzone(zone: .keyboardEdgeLeft, rect: Rect(x: 0, y: 0.10, width: 0.02, height: 0.66), priority: 3),
            Hotzone(zone: .keyboardEdgeRight, rect: Rect(x: 0.98, y: 0.10, width: 0.02, height: 0.66), priority: 3),
            Hotzone(zone: .screenEdgeLeft, rect: Rect(x: 0, y: 0, width: 0.01, height: 1), priority: 0),
            Hotzone(zone: .screenEdgeRight, rect: Rect(x: 0.99, y: 0, width: 0.01, height: 1), priority: 0)
        ]

        let rows: [(String, Double, Double, Double)] = [
            ("qwertyuiop", 0.12, 0.02, 0.96),
            ("asdfghjkl", 0.28, 0.06, 0.88),
            ("zxcvbnm", 0.44, 0.13, 0.74)
        ]

        for row in rows {
            let count = Double(row.0.count)
            let keyWidth = row.3 / count
            for (index, character) in row.0.enumerated() {
                zones.append(
                    Hotzone(
                        zone: .letter(String(character)),
                        rect: Rect(
                            x: row.2 + Double(index) * keyWidth,
                            y: row.1,
                            width: keyWidth * 0.92,
                            height: 0.14
                        ),
                        priority: 1
                    )
                )
            }
        }

        return HotzoneLayout(name: "iPhone Portrait", zones: zones)
    }()

    public static let macOSFloating: HotzoneLayout = {
        HotzoneLayout(
            name: "macOS Floating",
            zones: [
                Hotzone(zone: .candidateBar, rect: Rect(x: 0, y: 0, width: 1, height: 0.14), priority: 5),
                Hotzone(zone: .shift, rect: Rect(x: 0, y: 0.20, width: 0.12, height: 0.20), priority: 2),
                Hotzone(zone: .delete, rect: Rect(x: 0.88, y: 0.20, width: 0.12, height: 0.20), priority: 2),
                Hotzone(zone: .space, rect: Rect(x: 0.12, y: 0.72, width: 0.76, height: 0.20), priority: 2),
                Hotzone(zone: .keyboardEdgeLeft, rect: Rect(x: 0, y: 0.14, width: 0.02, height: 0.72), priority: 3),
                Hotzone(zone: .keyboardEdgeRight, rect: Rect(x: 0.98, y: 0.14, width: 0.02, height: 0.72), priority: 3),
                Hotzone(zone: .screenEdgeLeft, rect: Rect(x: 0, y: 0, width: 0.01, height: 1), priority: 0),
                Hotzone(zone: .screenEdgeRight, rect: Rect(x: 0.99, y: 0, width: 0.01, height: 1), priority: 0)
            ]
        )
    }()
}

public struct HotzoneEngine: Sendable {
    public var layout: HotzoneLayout
    public var dynamicHotzoneEnabled: Bool

    public init(layout: HotzoneLayout = .iPhonePortrait, dynamicHotzoneEnabled: Bool = true) {
        self.layout = layout
        self.dynamicHotzoneEnabled = dynamicHotzoneEnabled
    }

    public func zone(at point: Point) -> HotZone? {
        guard dynamicHotzoneEnabled else { return layout.zone(at: point) }
        return layout.zones
            .sorted { $0.priority > $1.priority }
            .first { hotzone in
                if case .letter = hotzone.zone {
                    return hotzone.rect.expandedBy(1.15).contains(point)
                }
                return hotzone.rect.contains(point)
            }?
            .zone
    }

    public func action(
        for zone: HotZone,
        event: GestureEvent,
        elapsed: TimeInterval = 0,
        gesture: inout GestureStateMachine
    ) -> GestureAction {
        switch (zone, event) {
        case (.candidateBar, .longPress):
            return .aiPanel
        case (.candidateBar, .tap), (.candidateBar, .doubleTap):
            return .none

        case (.letter(let key), .tap):
            return gesture.handle(.tap(key: key))
        case (.letter(let key), .longPress):
            return gesture.handle(.longPress(key: key), elapsed: elapsed)
        case (.letter(let key), .doubleTap):
            return gesture.handle(.doubleTap(key: key))

        case (.shift, .tap):
            return gesture.handle(.tap(key: "shift"))
        case (.shift, .doubleTap):
            return gesture.handle(.doubleTap(key: "shift"))
        case (.shift, .longPress):
            return .aiPanel

        case (.delete, .tap):
            return gesture.handle(.tap(key: "delete"))
        case (.delete, .longPress):
            return .clearComposition
        case (.delete, .swipe(_, let direction)):
            return gesture.handle(.swipe(key: "delete", direction: direction))

        case (.space, .tap):
            return gesture.handle(.tap(key: "space"))
        case (.space, .doubleTap):
            return gesture.handle(.doubleTap(key: "space"))
        case (.space, .longPress):
            return gesture.handle(.longPress(key: "space"), elapsed: elapsed)

        case (.globe, .longPress):
            return .aiPanel
        case (.globe, _):
            return .none

        case (.keyboardEdgeLeft, .tap), (.keyboardEdgeRight, .tap),
             (.screenEdgeLeft, .swipe), (.screenEdgeRight, .swipe):
            return .aiPanel

        case (.selectionOverlay, _):
            return .aiPanel

        default:
            return gesture.handle(event, elapsed: elapsed)
        }
    }
}
