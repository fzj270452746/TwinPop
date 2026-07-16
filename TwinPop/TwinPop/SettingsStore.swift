import Combine
import Foundation

/// 管理本地设置与最高分，全部数据仅保存在设备本地。
final class SettingsStore: ObservableObject {
    @Published var isSoundEnabled: Bool {
        didSet { defaults.set(isSoundEnabled, forKey: Keys.sound) }
    }

    @Published var difficulty: GameDifficulty {
        didSet { defaults.set(difficulty.rawValue, forKey: Keys.difficulty) }
    }

    @Published private(set) var highScore: Int {
        didSet { defaults.set(highScore, forKey: Keys.highScore) }
    }

    private let defaults: UserDefaults

    /// 初始化设置仓库并读取本地持久化值。
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isSoundEnabled = defaults.object(forKey: Keys.sound) as? Bool ?? true
        let rawDifficulty = defaults.string(forKey: Keys.difficulty) ?? GameDifficulty.normal.rawValue
        difficulty = GameDifficulty(rawValue: rawDifficulty) ?? .normal
        highScore = defaults.integer(forKey: Keys.highScore)
    }

    /// 按需更新最高分，避免较低分数覆盖本地记录。
    func submit(score: Int) {
        if score > highScore {
            highScore = score
        }
    }

    /// 清空本地最高分记录。
    func resetHighScore() {
        highScore = 0
    }
}

private extension SettingsStore {
    /// 统一管理 UserDefaults 键名，避免字符串散落在代码中。
    enum Keys {
        static let sound = "settings.sound"
        static let difficulty = "settings.difficulty"
        static let highScore = "scores.highScore"
    }
}
