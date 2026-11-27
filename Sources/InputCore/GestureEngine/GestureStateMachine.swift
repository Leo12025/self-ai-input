import Foundation

public enum SwipeDirection: String, Sendable, Equatable {
    case left, right, up, down
}

public enum GestureEvent: Sendable, Equatable {
    case tap(key: String)
    case doubleTap(key: String)
    case longPress(key: String)
    case swipe(key: String, direction: SwipeDirection)
    case secondFingerDown
    case move(dx: Double, dy: Double)
    case release
}

public enum GestureAction: Sendable, Equatable {
    case none
    case input(String)
    case uppercaseNext
    case capsLock
    case variantPanel(String)
    case trackpad
    case selection
    case aiPanel
    case deleteBackward
    case clearComposition
    case cursorMove(dx: Double, dy: Double)
}

public struct GestureStateMachine: Sendable {
    public var configuration: GestureConfiguration

    private enum State: Equatable {
        case idle
        case trackpad
        case selecting
    }

    private var state: State = .idle

    public init(configuration: GestureConfiguration = GestureConfiguration()) {
        self.configuration = configuration
    }

    public mutating func handle(_ event: GestureEvent, elapsed: TimeInterval = 0) -> GestureAction {
        switch event {
        case .tap(let key):
            switch state {
            case .trackpad, .selecting:
                return .aiPanel
            case .idle:
                if key == "shift" { return .uppercaseNext }
                if key == "delete" { return .deleteBackward }
                return .input(key)
            }

        case .doubleTap(let key):
            if key == "shift" { return .capsLock }
            if key == "space" { return .input(". ") }
            return .input(key)

        case .longPress(let key):
            guard elapsed >= configuration.longPressThreshold else { return .none }
            if key == "space" {
                state = .trackpad
                return .trackpad
            }
            return .variantPanel(key)

        case .swipe(let key, let direction):
            if key == "delete", direction == .left, configuration.swipeDeleteEnabled {
                return .clearComposition
            }
            return .none

        case .secondFingerDown:
            if state == .trackpad {
                state = .selecting
                return .selection
            }
            return .none

        case .move(let dx, let dy):
            if state == .trackpad || state == .selecting {
                return .cursorMove(dx: dx, dy: dy)
            }
            return .none

        case .release:
            state = .idle
            return .none
        }
    }
}
