import Combine
import Foundation

/// 管理核心玩法循环、计分、生命、等级和道具逻辑。
final class GameViewModel: ObservableObject {
    @Published private(set) var leftArea = GameAreaState()
    @Published private(set) var rightArea = GameAreaState()
    @Published private(set) var powerUps: [PowerUpType: PowerUpState] = [
        .bomb: PowerUpState(count: 1, cooldownRemaining: 0),
        .pause: PowerUpState(count: 1, cooldownRemaining: 0),
        .hint: PowerUpState(count: 2, cooldownRemaining: 0)
    ]
    @Published private(set) var isPaused = false
    @Published private(set) var isGameOver = false
    @Published private(set) var freezeRemaining: TimeInterval = 0
    @Published private(set) var gameOverSummary: GameOverSummary?

    var difficulty: GameDifficulty {
        didSet {
            resetSpawnTimers()
        }
    }

    private let settings: SettingsStore
    private var cancellables = Set<AnyCancellable>()
    private var tickTimer: AnyCancellable?
    private var leftSpawnElapsed: TimeInterval = 0
    private var rightSpawnElapsed: TimeInterval = 0
    private let tileSpawnEdge = 1.72
    private let tileEscapeEdge = 1.96
    private let tileKinds = [
        "1W", "2W", "3W", "4W", "5W", "6W", "7W", "8W", "9W",
        "1B", "2B", "3B", "4B", "5B", "6B", "7B", "8B", "9B",
        "1D", "2D", "3D", "4D", "5D", "6D", "7D", "8D", "9D",
        "E", "S", "W", "N", "R", "G", "Wh"
    ]

    /// 记录一次点击所需的麻将轻量状态，避免直接暴露区域内部数组。
    private struct TileSnapshot {
        let id: UUID
        let side: GameSide
        let kind: String
        let isSelected: Bool
    }

    /// 初始化游戏状态，并监听设置变化。
    init(settings: SettingsStore) {
        self.settings = settings
        difficulty = settings.difficulty
        leftArea.highScore = settings.highScore
        rightArea.highScore = settings.highScore

        settings.$difficulty
            .sink { [weak self] newDifficulty in
                self?.difficulty = newDifficulty
            }
            .store(in: &cancellables)
    }

    /// 开始或重开完整对局。
    func startNewGame() {
        leftArea = GameAreaState(highScore: settings.highScore)
        rightArea = GameAreaState(highScore: settings.highScore)
        powerUps = [
            .bomb: PowerUpState(count: 1, cooldownRemaining: 0),
            .pause: PowerUpState(count: 1, cooldownRemaining: 0),
            .hint: PowerUpState(count: 2, cooldownRemaining: 0)
        ]
        isPaused = false
        isGameOver = false
        freezeRemaining = 0
        gameOverSummary = nil
        resetSpawnTimers()
        tickTimer?.cancel()
        tickTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.tick(deltaTime: 1.0 / 30.0)
            }
    }

    /// 暂停或继续游戏。
    func togglePause() {
        guard !isGameOver else { return }
        isPaused.toggle()
    }

    /// 在进入后台时暂停游戏。
    func pauseForBackground() {
        guard !isGameOver else { return }
        isPaused = true
    }

    /// 处理麻将牌点击，匹配成功时消除并得分。
    func select(tileID: UUID) {
        guard !isPaused, !isGameOver else { return }
        AudioManager.shared.playTap(enabled: settings.isSoundEnabled)

        if updateSelection(in: .left, tileID: tileID) { return }
        _ = updateSelection(in: .right, tileID: tileID)
    }

    /// 使用指定道具并作用于对应区域。
    func usePowerUp(_ type: PowerUpType, side: GameSide) {
        guard !isPaused, !isGameOver else { return }
        guard var state = powerUps[type], state.count > 0, state.cooldownRemaining <= 0 else { return }

        state.count -= 1
        state.cooldownRemaining = 8
        powerUps[type] = state

        switch type {
        case .bomb:
            removeRandomPairs(side: side, limit: 3)
        case .pause:
            freezeRemaining = 5
        case .hint:
            highlightPair(side: side)
        }
    }

    /// 返回指定区域当前的牌数组。
    func tiles(for side: GameSide) -> [MahjongTile] {
        switch side {
        case .left: return leftArea.tiles
        case .right: return rightArea.tiles
        }
    }

    /// 返回指定区域当前状态。
    func area(for side: GameSide) -> GameAreaState {
        switch side {
        case .left: return leftArea
        case .right: return rightArea
        }
    }

    /// 游戏主循环，负责移动、刷新和冷却倒计时。
    private func tick(deltaTime: TimeInterval) {
        guard !isPaused, !isGameOver else { return }

        tickCooldowns(deltaTime: deltaTime)

        if freezeRemaining > 0 {
            freezeRemaining = max(0, freezeRemaining - deltaTime)
        } else {
            moveTiles(deltaTime: deltaTime)
        }

        spawnTilesIfNeeded(deltaTime: deltaTime)
        removeEscapedTiles()
    }

    /// 更新所有道具的冷却时间。
    private func tickCooldowns(deltaTime: TimeInterval) {
        for type in PowerUpType.allCases {
            guard var state = powerUps[type], state.cooldownRemaining > 0 else { continue }
            state.cooldownRemaining = max(0, state.cooldownRemaining - deltaTime)
            powerUps[type] = state
        }
    }

    /// 根据左右区域方向移动麻将牌。
    private func moveTiles(deltaTime: TimeInterval) {
        let levelBoost = 1.0 + Double(max(leftArea.level, rightArea.level) - 1) * 0.05
        let distance = difficulty.speed * levelBoost * deltaTime
        leftArea.tiles = leftArea.tiles.map { tile in
            var updated = tile
            updated.yPosition -= distance
            return updated
        }
        rightArea.tiles = rightArea.tiles.map { tile in
            var updated = tile
            updated.yPosition += distance
            return updated
        }
    }

    /// 按难度节奏在左右区域生成新麻将。
    private func spawnTilesIfNeeded(deltaTime: TimeInterval) {
        leftSpawnElapsed += deltaTime
        rightSpawnElapsed += deltaTime

        if leftSpawnElapsed >= difficulty.spawnInterval {
            spawnTile(in: .left)
            leftSpawnElapsed = 0
        }

        if rightSpawnElapsed >= difficulty.spawnInterval {
            spawnTile(in: .right)
            rightSpawnElapsed = 0
        }
    }

    /// 在指定区域生成单张麻将，并在堆叠过多时扣除生命。
    private func spawnTile(in side: GameSide) {
        if tiles(for: side).count >= difficulty.maximumTilesPerSide {
            loseLife(in: side)
            return
        }

        let tile = MahjongTile(
            id: UUID(),
            kind: tileKinds.randomElement() ?? "1W",
            side: side,
            column: Int.random(in: 0...1),
            yPosition: side == .left ? tileSpawnEdge : -tileSpawnEdge,
            isSelected: false,
            isHinted: false,
            isMismatched: false
        )

        mutateArea(side) { area in
            area.tiles.append(tile)
        }
    }

    /// 移除离开可见区域的麻将并计为区域压力。
    private func removeEscapedTiles() {
        if leftArea.tiles.contains(where: { $0.yPosition < -tileEscapeEdge }) {
            leftArea.tiles.removeAll { $0.yPosition < -tileEscapeEdge }
            loseLife(in: .left)
        }

        if rightArea.tiles.contains(where: { $0.yPosition > tileEscapeEdge }) {
            rightArea.tiles.removeAll { $0.yPosition > tileEscapeEdge }
            loseLife(in: .right)
        }
    }

    /// 处理左右跨区域选中和匹配，同一侧只能切换当前选择。
    private func updateSelection(in side: GameSide, tileID: UUID) -> Bool {
        guard let tappedTile = tileSnapshot(side: side, tileID: tileID) else { return false }

        if tappedTile.isSelected {
            updateTile(id: tileID, side: side) { tile in
                tile.isSelected = false
                tile.isHinted = false
                tile.isMismatched = false
            }
            return true
        }

        if let selectedTile = selectedTile(excluding: tileID) {
            if selectedTile.side == tappedTile.side {
                clearSelectionFeedback()
                updateTile(id: tileID, side: side) { tile in
                    tile.isSelected = true
                    tile.isHinted = false
                    tile.isMismatched = false
                }
            } else if selectedTile.kind == tappedTile.kind {
                removeMatchedTiles(first: selectedTile, second: tappedTile)
                scoreMatch(in: selectedTile.side)
                scoreMatch(in: tappedTile.side, playSound: false)
            } else {
                markMismatch(first: selectedTile, second: tappedTile)
            }
            return true
        }

        clearSelectionFeedback()
        updateTile(id: tileID, side: side) { tile in
            tile.isSelected = true
            tile.isHinted = false
            tile.isMismatched = false
        }
        return true
    }

    /// 查找指定麻将当前的轻量状态快照。
    private func tileSnapshot(side: GameSide, tileID: UUID) -> TileSnapshot? {
        guard let tile = tiles(for: side).first(where: { $0.id == tileID }) else { return nil }
        return TileSnapshot(id: tile.id, side: side, kind: tile.kind, isSelected: tile.isSelected)
    }

    /// 查找当前已选中的麻将，用于与下一次点击配对。
    private func selectedTile(excluding tileID: UUID) -> TileSnapshot? {
        for side in GameSide.allCases {
            if let tile = tiles(for: side).first(where: { $0.id != tileID && $0.isSelected }) {
                return TileSnapshot(id: tile.id, side: side, kind: tile.kind, isSelected: tile.isSelected)
            }
        }
        return nil
    }

    /// 更新指定麻将的显示状态。
    private func updateTile(id: UUID, side: GameSide, mutation: (inout MahjongTile) -> Void) {
        mutateArea(side) { area in
            guard let index = area.tiles.firstIndex(where: { $0.id == id }) else { return }
            mutation(&area.tiles[index])
        }
    }

    /// 清理所有临时选择和错误提示，避免多张牌同时处于焦点状态。
    private func clearSelectionFeedback() {
        for side in GameSide.allCases {
            mutateArea(side) { area in
                for index in area.tiles.indices {
                    area.tiles[index].isSelected = false
                    area.tiles[index].isHinted = false
                    area.tiles[index].isMismatched = false
                }
            }
        }
    }

    /// 移除匹配成功的两张麻将。
    private func removeMatchedTiles(first: TileSnapshot, second: TileSnapshot) {
        mutateArea(first.side) { area in
            area.tiles.removeAll { $0.id == first.id }
        }
        mutateArea(second.side) { area in
            area.tiles.removeAll { $0.id == second.id }
        }
    }

    /// 标记错误配对并在短暂动画后自动清理状态。
    private func markMismatch(first: TileSnapshot, second: TileSnapshot) {
        let mismatchedTiles = [first, second]
        for snapshot in mismatchedTiles {
            updateTile(id: snapshot.id, side: snapshot.side) { tile in
                tile.isSelected = false
                tile.isHinted = false
                tile.isMismatched = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self else { return }
            for snapshot in mismatchedTiles {
                self.updateTile(id: snapshot.id, side: snapshot.side) { tile in
                    tile.isMismatched = false
                }
            }
        }
    }

    /// 消除成功后更新积分、连击、等级和奖励。
    private func scoreMatch(in side: GameSide, playSound: Bool = true) {
        if playSound {
            AudioManager.shared.playMatch(enabled: settings.isSoundEnabled)
        }

        mutateArea(side) { area in
            area.combo = min(area.combo + 1, 5)
            area.removedPairs += 1
            let multiplier: Double
            switch area.combo {
            case 0...1: multiplier = 1.0
            case 2: multiplier = 1.5
            case 3: multiplier = 2.0
            case 4: multiplier = 2.5
            default: multiplier = 3.0
            }

            area.score += Int((10.0 * multiplier).rounded())
            let newLevel = max(1, area.score / 120 + 1)
            if newLevel > area.level {
                area.level = newLevel
                grantRandomPowerUp()
                AudioManager.shared.playLevelUp(enabled: settings.isSoundEnabled)
            }

            if area.removedPairs % 6 == 0 {
                grantRandomPowerUp()
            }

            if area.lives < 3, area.removedPairs % 8 == 0 {
                area.lives += 1
            }
        }

        submitHighScore()
    }

    /// 随机奖励一个免费道具。
    private func grantRandomPowerUp() {
        guard let type = PowerUpType.allCases.randomElement(), var state = powerUps[type] else { return }
        state.count += 1
        powerUps[type] = state
    }

    /// 记录指定区域压力，生命最低保留一颗以支持无尽游玩。
    private func loseLife(in side: GameSide) {
        mutateArea(side) { area in
            area.lives = max(1, area.lives - 1)
            area.combo = 0
        }
    }

    /// 随机消除指定区域中最多三对可匹配麻将。
    private func removeRandomPairs(side: GameSide, limit: Int) {
        var removed = 0
        while removed < limit {
            guard let pair = findPair(in: side) else { break }
            mutateArea(side) { area in
                area.tiles.removeAll { $0.id == pair.0 || $0.id == pair.1 }
            }
            scoreMatch(in: side)
            removed += 1
        }
    }

    /// 高亮显示指定区域中的一对可消除麻将。
    private func highlightPair(side: GameSide) {
        mutateArea(side) { area in
            for index in area.tiles.indices {
                area.tiles[index].isHinted = false
                area.tiles[index].isSelected = false
            }

            guard let pair = pairIDs(in: area.tiles) else { return }
            for index in area.tiles.indices where area.tiles[index].id == pair.0 || area.tiles[index].id == pair.1 {
                area.tiles[index].isHinted = true
            }
        }
    }

    /// 查找指定区域的第一对可消除麻将。
    private func findPair(in side: GameSide) -> (UUID, UUID)? {
        pairIDs(in: tiles(for: side))
    }

    /// 从牌数组中查找第一对相同类型麻将。
    private func pairIDs(in tiles: [MahjongTile]) -> (UUID, UUID)? {
        var seen: [String: UUID] = [:]
        for tile in tiles {
            if let firstID = seen[tile.kind] {
                return (firstID, tile.id)
            }
            seen[tile.kind] = tile.id
        }
        return nil
    }

    /// 汇总并保存最高分。
    private func submitHighScore() {
        let totalScore = leftArea.score + rightArea.score
        settings.submit(score: totalScore)
        leftArea.highScore = settings.highScore
        rightArea.highScore = settings.highScore
    }

    /// 停止游戏并生成结束页数据。
    private func finishGame() {
        isGameOver = true
        tickTimer?.cancel()
        submitHighScore()
        gameOverSummary = GameOverSummary(
            leftScore: leftArea.score,
            rightScore: rightArea.score,
            highScore: settings.highScore,
            level: max(leftArea.level, rightArea.level),
            removedPairs: leftArea.removedPairs + rightArea.removedPairs
        )
        AudioManager.shared.playGameOver(enabled: settings.isSoundEnabled)
    }

    /// 重置左右刷新计时器。
    private func resetSpawnTimers() {
        leftSpawnElapsed = 0
        rightSpawnElapsed = 0
    }

    /// 将左右区域的可变访问集中起来，保持调用处简洁。
    private func mutateArea(_ side: GameSide, mutation: (inout GameAreaState) -> Void) {
        switch side {
        case .left:
            mutation(&leftArea)
        case .right:
            mutation(&rightArea)
        }
    }
}
