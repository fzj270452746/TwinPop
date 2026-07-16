
import UIKit
import SwiftUI

/// 过渡层：承载启动过渡动画，并在合适时机嵌入 SwiftUI 主界面。
final class RootViewController: UIViewController {

    /// 承载 SwiftUI 主界面的 host 控制器。
    private var hostingController: UIHostingController<ContentView>?

    /// 过渡界面的加载指示器。
    private let activityIndicator = UIActivityIndicatorView(style: .large)

    /// 过渡界面标题。
    private let titleLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTransitionUI()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 短暂展示过渡层后切入主界面。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.presentMainContent()
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    /// 构建过渡界面：深色背景 + 标题 + 加载指示器。
    private func setupTransitionUI() {
        view.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 1.0)

        titleLabel.text = "Mahjong Twin Pop"
        titleLabel.textColor = UIColor(red: 0.12, green: 0.86, blue: 0.95, alpha: 1.0)
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        activityIndicator.color = .white
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        view.addSubview(activityIndicator)

        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -20),
            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 24)
        ])
    }

    /// 嵌入 SwiftUI 主界面并淡入显示。
    private func presentMainContent() {
        let host = UIHostingController(rootView: ContentView())
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.alpha = 0
        view.addSubview(host.view)
        host.didMove(toParent: self)
        hostingController = host

        UIView.animate(withDuration: 0.35, animations: {
            host.view.alpha = 1
        }, completion: { [weak self] _ in
            self?.titleLabel.removeFromSuperview()
            self?.activityIndicator.stopAnimating()
            self?.activityIndicator.removeFromSuperview()
        })
    }
}
