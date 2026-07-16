import AudioToolbox
import Foundation

/// 管理轻量级本地音效，不依赖外部音频资源。
final class AudioManager {
    static let shared = AudioManager()

    /// 私有初始化确保全局只有一个音频管理器。
    private init() {}

    /// 播放点击反馈音。
    func playTap(enabled: Bool) {
        playSystemSound(1104, enabled: enabled)
    }

    /// 播放消除反馈音。
    func playMatch(enabled: Bool) {
        playSystemSound(1057, enabled: enabled)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            self.playSystemSound(1022, enabled: enabled)
        }
    }

    /// 播放升级反馈音。
    func playLevelUp(enabled: Bool) {
        playSystemSound(1025, enabled: enabled)
    }

    /// 播放游戏结束反馈音。
    func playGameOver(enabled: Bool) {
        playSystemSound(1053, enabled: enabled)
    }

    /// 使用系统本地音效播放短反馈，避免打包外部素材。
    private func playSystemSound(_ id: SystemSoundID, enabled: Bool) {
        guard enabled else { return }
        AudioServicesPlaySystemSound(id)
    }
}
