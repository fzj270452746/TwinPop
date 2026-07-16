//
//  SceneDelegate.swift
//  TwinPop
//
//  负责创建窗口并挂载过渡层根控制器。
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        let window = UIWindow(windowScene: windowScene)
        // 过渡层作为根控制器，先展示过渡界面再切入 SwiftUI 主界面。
        window.rootViewController = RootViewController()
        window.makeKeyAndVisible()
        self.window = window
    }
}
