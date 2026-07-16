import SwiftUI

/// 游戏 UI 的高饱和配色，避免依赖较新系统颜色接口。
private enum AnimePalette {
    static let cyan = Color(red: 0.12, green: 0.86, blue: 0.95)
}

/// 应用根视图，负责页面切换和全局设置注入。
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: SettingsStore
    @StateObject private var game: GameViewModel
    @State private var screen: AppScreen = .menu

    /// 创建设置仓库和游戏 ViewModel，确保二者共享同一个本地设置实例。
    init() {
        let settings = SettingsStore()
        _settings = StateObject(wrappedValue: settings)
        _game = StateObject(wrappedValue: GameViewModel(settings: settings))
    }

    var body: some View {
        ZStack {
            AppBackground()
            activeScreen
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                game.pauseForBackground()
            }
        }
    }

    /// 根据当前页面枚举构造对应界面。
    @ViewBuilder
    private var activeScreen: some View {
        switch screen {
        case .menu:
            MainMenuView(settings: settings) { target in
                if target == .game {
                    game.startNewGame()
                }
                withAnimation(.easeInOut(duration: 0.2)) {
                    screen = target
                }
            }
        case .game:
            GameScreenView(settings: settings, game: game) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    screen = .menu
                }
            }
        case .settings:
            SettingsScreenView(settings: settings) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    screen = .menu
                }
            }
        case .howToPlay:
            InfoScreenView(
                title: "How to Play",
                rows: [
                    InfoRow(icon: "rectangle.split.2x1.fill", text: "Pick one tile from the left field and one matching tile from the right field."),
                    InfoRow(icon: "hand.tap.fill", text: "Tapping another tile on the same side only changes your selection."),
                    InfoRow(icon: "arrow.down.and.line.horizontal.and.arrow.up", text: "Left tiles drift downward while right tiles drift upward."),
                    InfoRow(icon: "sparkles", text: "Choose Left or Right before using a power-up to set its target field."),
                    InfoRow(icon: "infinity", text: "The game is endless, so keep matching tiles and chasing a higher score.")
                ],
                buttonTitle: "Back to Menu",
                onBack: { screen = .menu }
            )
        case .about:
            InfoScreenView(
                title: "About",
                rows: [
                    InfoRow(icon: "app.gift.fill", text: "Mahjong Twin Pop is an offline casual matching game."),
                    
                    InfoRow(icon: "cube.fill", text: "Tiles are original procedural 3D models for puzzle play only."),
                    InfoRow(icon: "checkmark.seal.fill", text: "Mahjong symbols are decorative and unrelated to gambling.")
                ],
                buttonTitle: "Back to Menu",
                onBack: { screen = .menu }
            )
        }
    }
}

/// 应用通用渐变背景。
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.20),
                    Color(red: 0.14, green: 0.15, blue: 0.36),
                    Color(red: 0.30, green: 0.13, blue: 0.40)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(AnimePalette.cyan.opacity(0.26))
                .blur(radius: 70)
                .offset(x: -150, y: -270)

            Circle()
                .fill(Color.pink.opacity(0.24))
                .blur(radius: 84)
                .offset(x: 170, y: 210)

            LinearGradient(
                colors: [Color.white.opacity(0.08), Color.clear, Color.white.opacity(0.05)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

/// 主菜单界面，展示 Logo、难度选择和入口按钮。
struct MainMenuView: View {
    @ObservedObject var settings: SettingsStore
    let navigate: (AppScreen) -> Void

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: scaled(18, proxy)) {
                Spacer(minLength: scaled(16, proxy))

                VStack(spacing: scaled(8, proxy)) {
                    Text("Mahjong")
                        .font(.system(size: scaled(30, proxy), weight: .bold, design: .rounded))
                    Text("Twin Pop")
                        .font(.system(size: scaled(48, proxy), weight: .heavy, design: .rounded))
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.35), radius: 12, x: 0, y: 6)

                DifficultyPicker(settings: settings)
                    .padding(.horizontal, scaled(24, proxy))

                VStack(spacing: scaled(12, proxy)) {
                    MenuButton(title: "Play", icon: "play.fill") {
                        navigate(.game)
                    }
                    MenuButton(title: "Settings", icon: "gearshape.fill") {
                        navigate(.settings)
                    }
                    MenuButton(title: "How to Play", icon: "questionmark.circle.fill") {
                        navigate(.howToPlay)
                    }
                    MenuButton(title: "About", icon: "info.circle.fill") {
                        navigate(.about)
                    }
                }
                .padding(.horizontal, scaled(32, proxy))

                Spacer(minLength: scaled(20, proxy))
            }
            .padding(.vertical, scaled(18, proxy))
        }
    }

}

/// 游戏主界面，组合 SceneKit 场景、分数栏、道具和暂停控制。
struct GameScreenView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var game: GameViewModel
    @State private var selectedPowerUpSide: GameSide = .left
    let backToMenu: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                VStack(spacing: scaled(5, proxy)) {
                    topBar(proxy: proxy)
                    scoreBoard(proxy: proxy)

                    MahjongSceneView(
                        leftTiles: game.tiles(for: .left),
                        rightTiles: game.tiles(for: .right),
                        onTileTap: game.select(tileID:)
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: playFieldHeight(proxy: proxy))
                    .background(
                        LinearGradient(
                            colors: [Color.white.opacity(0.16), AnimePalette.cyan.opacity(0.08), Color.purple.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: scaled(26, proxy), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: scaled(26, proxy), style: .continuous)
                            .stroke(
                                LinearGradient(colors: [.white.opacity(0.72), AnimePalette.cyan.opacity(0.40), .pink.opacity(0.46)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.4
                            )
                    )
                    .shadow(color: AnimePalette.cyan.opacity(0.22), radius: 24, x: 0, y: 8)
                    .padding(.horizontal, scaled(4, proxy))

                    powerUpBar(proxy: proxy)
                    Spacer(minLength: 0)
                }
                .padding(.top, scaled(5, proxy))
                .padding(.bottom, max(proxy.safeAreaInsets.bottom, scaled(6, proxy)))

                if game.isPaused {
                    PauseOverlay(onResume: game.togglePause, onRestart: game.startNewGame, onMenu: backToMenu)
                }

                if game.isGameOver, let summary = game.gameOverSummary {
                    GameOverOverlay(summary: summary, onPlayAgain: game.startNewGame, onMenu: backToMenu)
                }
            }
        }
    }

    /// 根据可用高度扩大主游戏区域，并为顶部状态和底部道具保留空间。
    private func playFieldHeight(proxy: GeometryProxy) -> CGFloat {
        let reservedHeight = scaled(206, proxy) + proxy.safeAreaInsets.bottom
        let preferredHeight = proxy.size.height * 0.76
        let availableHeight = max(scaled(430, proxy), proxy.size.height - reservedHeight)
        return min(preferredHeight, availableHeight)
    }

    /// 构建顶部控制栏。
    private func topBar(proxy: GeometryProxy) -> some View {
        HStack {
            Button(action: game.togglePause) {
                Image(systemName: game.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: scaled(18, proxy), weight: .black, design: .rounded))
                    .frame(width: scaled(54, proxy), height: scaled(40, proxy))
            }
            .buttonStyle(IconPillButtonStyle())
            .accessibilityLabel(game.isPaused ? "Resume" : "Pause")

            Spacer()

            Text(settings.difficulty.rawValue)
                .font(.system(.caption, design: .rounded).weight(.black))
                .foregroundColor(.white.opacity(0.82))
                .padding(.horizontal, scaled(12, proxy))
                .padding(.vertical, scaled(8, proxy))
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(.horizontal, scaled(8, proxy))
    }

    /// 构建左右区域分数面板。
    private func scoreBoard(proxy: GeometryProxy) -> some View {
        HStack(spacing: scaled(8, proxy)) {
            AreaStatusCard(side: .left, area: game.area(for: .left))
            AreaStatusCard(side: .right, area: game.area(for: .right))
        }
        .padding(.horizontal, scaled(8, proxy))
    }

    /// 构建道具栏和作用区域选择。
    private func powerUpBar(proxy: GeometryProxy) -> some View {
        VStack(spacing: scaled(6, proxy)) {
            Picker("Target", selection: $selectedPowerUpSide) {
                Text("Left").tag(GameSide.left)
                Text("Right").tag(GameSide.right)
            }
            .pickerStyle(SegmentedPickerStyle())
            .padding(.horizontal, scaled(48, proxy))

            HStack(spacing: scaled(8, proxy)) {
                ForEach(PowerUpType.allCases) { type in
                    PowerUpButton(type: type, state: game.powerUps[type]) {
                        game.usePowerUp(type, side: selectedPowerUpSide)
                    }
                }
            }
            .padding(.horizontal, scaled(8, proxy))

            if game.freezeRemaining > 0 {
                Text("Freeze: \(Int(ceil(game.freezeRemaining)))s")
                    .font(.system(.caption, design: .rounded).bold())
                    .foregroundColor(.white.opacity(0.85))
            }
        }
    }
}

/// 单个区域的分数、等级、生命展示卡片。
struct AreaStatusCard: View {
    let side: GameSide
    let area: GameAreaState

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(side == .left ? "Left" : "Right")
                    .font(.system(.subheadline, design: .rounded).weight(.black))
                Spacer()
                Text("Lv \(area.level)")
                    .font(.system(.caption, design: .rounded).weight(.black))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.18))
                    .clipShape(Capsule())
            }

            HStack {
                Text("Score \(area.score)")
                Spacer()
                Text(String(repeating: "♥", count: area.lives))
                    .foregroundColor(.pink)
            }
            .font(.system(.caption, design: .rounded).bold())

            Text("Combo x\(area.combo)")
                .font(.system(.caption2, design: .rounded).weight(.heavy))
                .foregroundColor(.yellow.opacity(0.92))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                colors: side == .left
                    ? [AnimePalette.cyan.opacity(0.34), Color.blue.opacity(0.18)]
                    : [Color.purple.opacity(0.34), Color.pink.opacity(0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 1))
        .shadow(color: (side == .left ? AnimePalette.cyan : Color.pink).opacity(0.18), radius: 10, x: 0, y: 5)
    }
}

/// 道具按钮，显示数量和冷却时间。
struct PowerUpButton: View {
    let type: PowerUpType
    let state: PowerUpState?
    let action: () -> Void

    private var isReady: Bool {
        guard let state else { return false }
        return state.count > 0 && state.cooldownRemaining <= 0
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: type.icon)
                    .font(.system(.title3, design: .rounded).weight(.black))
                Text(footerText)
                    .font(.system(.caption2, design: .rounded).bold())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
        }
        .buttonStyle(PowerUpButtonStyle(isReady: isReady))
        .disabled(!isReady)
        .accessibilityLabel(type.rawValue)
    }

    /// 根据道具状态生成底部描述文本。
    private var footerText: String {
        guard let state else { return "x0" }
        if state.cooldownRemaining > 0 {
            return "\(Int(ceil(state.cooldownRemaining)))s"
        }
        return "x\(state.count)"
    }
}

/// 设置页面，管理音频、难度和本地最高分。
struct SettingsScreenView: View {
    @ObservedObject var settings: SettingsStore
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            HeaderView(title: "Settings", onBack: onBack)

            VStack(spacing: 18) {
                Toggle("Sound Effects", isOn: $settings.isSoundEnabled)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Difficulty")
                        .font(.headline)
                    DifficultyPicker(settings: settings)
                }

                HStack {
                    Text("High Score")
                    Spacer()
                    Text("\(settings.highScore)")
                        .fontWeight(.bold)
                }

                Button("Reset High Score") {
                    settings.resetHighScore()
                }
                .buttonStyle(PillButtonStyle(color: .red))
            }
            .foregroundColor(.white)
            .padding(20)
            .background(Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 20)

            Spacer()
        }
        .padding(.top, 24)
    }
}

/// 信息行数据，用于玩法和关于页面。
struct InfoRow: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}

/// 通用信息页面，用于玩法说明和关于。
struct InfoScreenView: View {
    let title: String
    let rows: [InfoRow]
    let buttonTitle: String
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            HeaderView(title: title, onBack: onBack)

            VStack(spacing: 12) {
                ForEach(rows) { row in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: row.icon)
                            .font(.title2)
                            .foregroundColor(.yellow)
                            .frame(width: 34)
                        Text(row.text)
                            .font(.system(.callout, design: .rounded).weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 20)

            Button(buttonTitle, action: onBack)
                .buttonStyle(PillButtonStyle())
                .padding(.horizontal, 40)

            Spacer()
        }
        .padding(.top, 24)
    }
}

/// 页面标题栏，包含返回按钮。
struct HeaderView: View {
    let title: String
    let onBack: () -> Void

    var body: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(10)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Circle())
            }

            Spacer()

            Text(title)
                .font(.title.bold())
                .foregroundColor(.white)

            Spacer()

            Color.clear
                .frame(width: 42, height: 42)
        }
        .padding(.horizontal, 18)
    }
}

/// 游戏暂停弹窗。
struct PauseOverlay: View {
    let onResume: () -> Void
    let onRestart: () -> Void
    let onMenu: () -> Void

    var body: some View {
        ModalPanel(title: "Paused") {
            Button("Resume", action: onResume)
                .buttonStyle(PillButtonStyle())
            Button("Restart", action: onRestart)
                .buttonStyle(PillButtonStyle(color: .orange))
            Button("Back to Menu", action: onMenu)
                .buttonStyle(PillButtonStyle(color: .gray))
        }
    }
}

/// 游戏结束弹窗。
struct GameOverOverlay: View {
    let summary: GameOverSummary
    let onPlayAgain: () -> Void
    let onMenu: () -> Void

    var body: some View {
        ModalPanel(title: "Game Over") {
            VStack(spacing: 8) {
                Text("Final Score \(summary.leftScore + summary.rightScore)")
                Text("High Score \(summary.highScore)")
                Text("Level \(summary.level)")
                Text("Pairs Cleared \(summary.removedPairs)")
            }
            .font(.headline)
            .foregroundColor(.white)

            Button("Play Again", action: onPlayAgain)
                .buttonStyle(PillButtonStyle())
            Button("Back to Menu", action: onMenu)
                .buttonStyle(PillButtonStyle(color: .gray))
        }
    }
}

/// 通用居中弹窗面板。
struct ModalPanel<Content: View>: View {
    let title: String
    let content: Content

    /// 保存弹窗标题和内容构造器。
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Text(title)
                    .font(.system(.largeTitle, design: .rounded).weight(.black))
                    .foregroundColor(.white)
                content
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.13, green: 0.16, blue: 0.34).opacity(0.98),
                        Color(red: 0.27, green: 0.12, blue: 0.34).opacity(0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.white.opacity(0.28), lineWidth: 1))
            .shadow(color: .pink.opacity(0.24), radius: 24, x: 0, y: 12)
            .padding(24)
        }
    }
}

/// 难度选择器。
struct DifficultyPicker: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Picker("Difficulty", selection: $settings.difficulty) {
            ForEach(GameDifficulty.allCases) { difficulty in
                Text(difficulty.rawValue).tag(difficulty)
            }
        }
        .pickerStyle(SegmentedPickerStyle())
    }
}

/// 菜单主按钮。
struct MenuButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                Text(title)
                    .fontWeight(.bold)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .buttonStyle(MenuButtonStyle())
    }
}

/// 菜单按钮样式。
struct MenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(
                LinearGradient(
                    colors: [
                        Color.white.opacity(configuration.isPressed ? 0.30 : 0.20),
                        AnimePalette.cyan.opacity(configuration.isPressed ? 0.18 : 0.10),
                        Color.pink.opacity(configuration.isPressed ? 0.16 : 0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 胶囊按钮样式。
struct PillButtonStyle: ButtonStyle {
    var color: Color = .blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.black))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(
                LinearGradient(
                    colors: [
                        color.opacity(configuration.isPressed ? 0.58 : 0.88),
                        Color.pink.opacity(configuration.isPressed ? 0.32 : 0.52)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// 游戏页图标按钮样式，用更小控件给麻将区域留空间。
struct IconPillButtonStyle: ButtonStyle {
    var color: Color = .blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(
                LinearGradient(
                    colors: [
                        color.opacity(configuration.isPressed ? 0.58 : 0.88),
                        Color.pink.opacity(configuration.isPressed ? 0.32 : 0.52)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// 道具按钮样式。
struct PowerUpButtonStyle: ButtonStyle {
    let isReady: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .background(
                LinearGradient(
                    colors: isReady
                        ? [Color.blue.opacity(configuration.isPressed ? 0.58 : 0.86), Color.purple.opacity(0.70)]
                        : [Color.gray.opacity(0.56), Color.gray.opacity(0.36)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(isReady ? 0.22 : 0.10), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

/// 根据屏幕尺寸缩放布局数值，保持 iPhone 与 iPad 上的比例稳定。
private func scaled(_ value: CGFloat, _ proxy: GeometryProxy) -> CGFloat {
    let base = min(proxy.size.width, proxy.size.height)
    return value * max(0.82, min(1.35, base / 390.0))
}

#Preview {
    ContentView()
}
