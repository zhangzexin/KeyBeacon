import Foundation

public enum PrimaryStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case pill
    case border
    case hud
    case custom

    public var id: String { rawValue }
}

public enum AccentTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case emerald
    case blue
    case violet
    case amber
    case rose
    case aurora
    case custom

    public var id: String { rawValue }

    public var primaryHex: String {
        switch self {
        case .emerald: return "#30D158"
        case .blue: return "#0A84FF"
        case .violet: return "#BF5AF2"
        case .amber: return "#FF9F0A"
        case .rose: return "#FF375F"
        case .aurora: return "#00C7BE"
        case .custom: return "#30D158"
        }
    }

    public var secondaryHex: String {
        switch self {
        case .emerald: return "#00C7BE"
        case .blue: return "#5AC8FA"
        case .violet: return "#5E5CE6"
        case .amber: return "#FFD60A"
        case .rose: return "#FF6482"
        case .aurora: return "#5E5CE6"
        case .custom: return "#00C7BE"
        }
    }

    public static var quickSwatches: [AccentTheme] {
        [.emerald, .blue, .violet, .amber, .rose, .aurora]
    }
}

public enum PillPosition: String, CaseIterable, Codable, Sendable, Identifiable {
    case topCenter
    case topLeft
    case topRight
    case bottomCenter

    public var id: String { rawValue }
}

public enum BorderAnimationStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case breathing
    case staticGlow
    case pulseOnSwitch

    public var id: String { rawValue }
}

public enum DisplayScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case mainOnly
    case allScreens
    case activeScreen
    case selectedScreens

    public var id: String { rawValue }
}

public struct DisplayInfo: Identifiable, Equatable, Hashable, Sendable {
    public let id: UInt32
    public let name: String
    public let width: Int
    public let height: Int
    public let isPrimary: Bool

    public init(id: UInt32, name: String, width: Int, height: Int, isPrimary: Bool) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.isPrimary = isPrimary
    }

    public var resolutionText: String {
        "\(width)×\(height)"
    }
}

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case zhHans
    case en

    public var id: String { rawValue }
}

public enum SwitchSound: String, CaseIterable, Codable, Sendable, Identifiable {
    case none
    case tink = "Tink"
    case pop = "Pop"
    case glass = "Glass"
    case hero = "Hero"
    case submarine = "Submarine"

    public var id: String { rawValue }
}
