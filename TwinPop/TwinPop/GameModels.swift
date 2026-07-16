import Foundation
import SwiftUI

/// 表示游戏当前所在页面。
enum AppScreen {
    case menu
    case game
    case settings
    case howToPlay
    case about
}

/// 表示游戏难度及其对应的节奏参数。
enum GameDifficulty: String, CaseIterable, Identifiable {
    case easy = "Easy"
    case normal = "Normal"
    case hard = "Hard"

    var id: String { rawValue }

    var speed: Double {
        switch self {
        case .easy: return 0.20
        case .normal: return 0.30
        case .hard: return 0.42
        }
    }

    var spawnInterval: TimeInterval {
        switch self {
        case .easy: return 1.90
        case .normal: return 1.45
        case .hard: return 1.08
        }
    }

    var maximumTilesPerSide: Int {
        switch self {
        case .easy: return 32
        case .normal: return 36
        case .hard: return 40
        }
    }
}

/// 表示左右两个互相独立的游戏区域。
enum GameSide: String, CaseIterable, Identifiable {
    case left
    case right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return "Left Field"
        case .right: return "Right Field"
        }
    }
}

/// 表示一个可在 SceneKit 中渲染的麻将牌。
struct MahjongTile: Identifiable, Equatable {
    let id: UUID
    let kind: String
    let side: GameSide
    let column: Int
    var yPosition: Double
    var isSelected: Bool
    var isHinted: Bool
    var isMismatched: Bool
}

/// 表示单个区域的积分、生命和等级状态。
struct GameAreaState {
    var score = 0
    var highScore = 0
    var level = 1
    var lives = 3
    var combo = 0
    var removedPairs = 0
    var tiles: [MahjongTile] = []
}

/// 表示玩家可使用的免费道具类型。
enum PowerUpType: String, CaseIterable, Identifiable {
    case bomb = "Bomb"
    case pause = "Freeze"
    case hint = "Hint"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .bomb: return "burst.fill"
        case .pause: return "pause.circle.fill"
        case .hint: return "lightbulb.fill"
        }
    }
}

/// 表示单个道具的数量与冷却状态。
struct PowerUpState {
    var count: Int
    var cooldownRemaining: TimeInterval
}

/// 表示游戏结束时展示的总结数据。
struct GameOverSummary {
    let leftScore: Int
    let rightScore: Int
    let highScore: Int
    let level: Int
    let removedPairs: Int
}
