import SceneKit
import SwiftUI
import UIKit

/// 将 SceneKit 3D 场景嵌入 SwiftUI，并同步 ViewModel 中的麻将牌状态。
struct MahjongSceneView: UIViewRepresentable {
    let leftTiles: [MahjongTile]
    let rightTiles: [MahjongTile]
    let onTileTap: (UUID) -> Void

    /// 创建 SceneKit 视图和基础场景。
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.isPlaying = true

        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tapGesture)
        context.coordinator.configureScene()
        return view
    }

    /// 根据 SwiftUI 状态刷新 SceneKit 节点。
    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.onTileTap = onTileTap
        context.coordinator.syncTiles(leftTiles + rightTiles)
    }

    /// 创建协调器，负责 UIKit 手势与 SceneKit 节点管理。
    func makeCoordinator() -> Coordinator {
        Coordinator(onTileTap: onTileTap)
    }

    /// 管理 SceneKit 场景、节点复用和点击命中检测。
    final class Coordinator: NSObject {
        let scene = SCNScene()
        var onTileTap: (UUID) -> Void
        private var tileNodes: [UUID: SCNNode] = [:]
        private let tileRoot = SCNNode()

        /// 保存点击回调以便 SceneKit 手势调用 SwiftUI 逻辑。
        init(onTileTap: @escaping (UUID) -> Void) {
            self.onTileTap = onTileTap
            super.init()
        }

        /// 配置摄像机、灯光、左右区域背景和边界。
        func configureScene() {
            scene.rootNode.addChildNode(tileRoot)
            scene.background.contents = UIColor.clear

            let camera = SCNCamera()
            camera.usesOrthographicProjection = true
            camera.orthographicScale = 6.65
            let cameraNode = SCNNode()
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(0, 0, 8)
            scene.rootNode.addChildNode(cameraNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 620
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = 880
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.eulerAngles = SCNVector3(-0.7, 0.4, 0.1)
            scene.rootNode.addChildNode(keyNode)

            addFieldBackground(x: -1.76, color: UIColor(red: 0.13, green: 0.86, blue: 0.92, alpha: 0.22))
            addFieldBackground(x: 1.76, color: UIColor(red: 0.78, green: 0.38, blue: 1.0, alpha: 0.22))
        }

        /// 同步最新麻将数组，新增、更新或移除节点。
        func syncTiles(_ tiles: [MahjongTile]) {
            let activeIDs = Set(tiles.map(\.id))

            let removedIDs = tileNodes.keys.filter { !activeIDs.contains($0) }
            for id in removedIDs {
                guard let node = tileNodes[id] else { continue }
                playRemovalEffect(at: node.presentation.position)
                node.runAction(.sequence([.scale(to: 0.1, duration: 0.16), .removeFromParentNode()]))
                tileNodes.removeValue(forKey: id)
            }

            for tile in tiles {
                let node = tileNodes[tile.id] ?? makeTileNode(tile: tile)
                tileNodes[tile.id] = node
                if node.parent == nil {
                    tileRoot.addChildNode(node)
                }

                let target = position(for: tile)
                node.runAction(.move(to: target, duration: 0.08))
                applyVisualState(tile, to: node)
            }
        }

        /// 处理玩家点击并把命中的麻将 ID 回传给 ViewModel。
        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? SCNView else { return }
            let location = recognizer.location(in: view)
            let hits = view.hitTest(location, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
            guard let node = hits.compactMap({ tileNode(from: $0.node) }).first,
                  let name = node.name,
                  let id = UUID(uuidString: String(name.dropFirst(5))) else {
                return
            }
            onTileTap(id)
        }

        /// 根据游戏区域和列索引计算 SceneKit 坐标。
        private func position(for tile: MahjongTile) -> SCNVector3 {
            let baseX: Float
            switch tile.side {
            case .left:
                baseX = tile.column == 0 ? -2.54 : -0.98
            case .right:
                baseX = tile.column == 0 ? 0.98 : 2.54
            }
            return SCNVector3(baseX, Float(tile.yPosition * 3.30), 0)
        }

        /// 创建单张程序化 3D 麻将牌节点。
        private func makeTileNode(tile: MahjongTile) -> SCNNode {
            let box = SCNBox(width: 1.22, height: 1.54, length: 0.30, chamferRadius: 0.13)
            box.materials = tileMaterials(for: tile)

            let node = SCNNode(geometry: box)
            node.name = "tile:\(tile.id.uuidString)"
            node.scale = SCNVector3(0.1, 0.1, 0.1)
            node.eulerAngles = SCNVector3(-0.08, 0.05, 0)
            node.runAction(.scale(to: 1.0, duration: 0.18))

            let facePlate = makeFacePlateNode(for: tile.kind)
            node.addChildNode(facePlate)
            return node
        }

        /// 从命中节点向上查找真正的麻将根节点。
        private func tileNode(from node: SCNNode) -> SCNNode? {
            var current: SCNNode? = node
            while let candidate = current {
                if candidate.name?.hasPrefix("tile:") == true {
                    return candidate
                }
                current = candidate.parent
            }
            return nil
        }

        /// 创建带有完整中国麻将图案贴图的凹面牌面。
        private func makeFacePlateNode(for kind: String) -> SCNNode {
            let plane = SCNPlane(width: 1.00, height: 1.26)
            plane.cornerRadius = 0.075
            let material = SCNMaterial()
            material.diffuse.contents = makeMahjongFaceImage(for: kind)
            material.specular.contents = UIColor.white.withAlphaComponent(0.45)
            material.roughness.contents = 0.34
            material.isDoubleSided = false
            plane.firstMaterial = material

            let node = SCNNode(geometry: plane)
            node.position = SCNVector3(0, 0.02, 0.158)
            return node
        }

        /// 将内部牌型编码转换成中国麻将常见牌面字样。
        private func mahjongDisplayText(for kind: String) -> String {
            let numberMap = [
                "1": "一", "2": "二", "3": "三", "4": "四", "5": "五",
                "6": "六", "7": "七", "8": "八", "9": "九"
            ]

            if let number = kind.first.map(String.init), let text = numberMap[number] {
                if kind.hasSuffix("W") { return "\(text)萬" }
                if kind.hasSuffix("B") { return "\(text)筒" }
                if kind.hasSuffix("D") { return "\(text)索" }
            }

            switch kind {
            case "E": return "東"
            case "S": return "南"
            case "W": return "西"
            case "N": return "北"
            case "R": return "中"
            case "G": return "發"
            case "Wh": return "白"
            default: return kind
            }
        }

        /// 根据麻将花色返回传统红绿黑三色墨色。
        private func mahjongInkColor(for kind: String) -> UIColor {
            if kind.hasSuffix("B") || kind == "G" {
                return UIColor(red: 0.06, green: 0.48, blue: 0.18, alpha: 1)
            }
            if kind.hasSuffix("W") || kind == "R" {
                return UIColor(red: 0.78, green: 0.06, blue: 0.06, alpha: 1)
            }
            return UIColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 1)
        }

        /// 绘制中国麻将牌面贴图，避免使用浮在牌面上方的文字节点。
        private func makeMahjongFaceImage(for kind: String) -> UIImage {
            let size = CGSize(width: 256, height: 320)
            let renderer = UIGraphicsImageRenderer(size: size)
            return renderer.image { context in
                let rect = CGRect(origin: .zero, size: size)
                let faceRect = rect.insetBy(dx: 14, dy: 14)
                let facePath = UIBezierPath(roundedRect: faceRect, cornerRadius: 24)
                UIColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 1).setFill()
                facePath.fill()

                UIColor(red: 0.82, green: 0.72, blue: 0.48, alpha: 0.34).setStroke()
                facePath.lineWidth = 5
                facePath.stroke()

                drawMahjongCornerMarks(in: faceRect, context: context.cgContext)

                if !drawNumberedMahjongFace(for: kind, in: faceRect, context: context.cgContext) {
                    let inkColor = mahjongInkColor(for: kind)
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.alignment = .center
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: UIFont(name: "PingFangSC-Semibold", size: 78) ?? UIFont.boldSystemFont(ofSize: 78),
                        .foregroundColor: inkColor,
                        .paragraphStyle: paragraph
                    ]
                    let text = mahjongDisplayText(for: kind)
                    let textRect = CGRect(x: 26, y: 112, width: 204, height: 100)
                    text.draw(in: textRect, withAttributes: attributes)
                }
            }
        }

        /// 按花色绘制中国麻将数牌，返回是否已经完成绘制。
        private func drawNumberedMahjongFace(for kind: String, in rect: CGRect, context: CGContext) -> Bool {
            guard let number = mahjongNumber(for: kind) else { return false }

            if kind.hasSuffix("W") {
                drawWanFace(number: number, in: rect)
                return true
            }

            if kind.hasSuffix("B") {
                drawDotFace(count: number, in: rect, context: context)
                return true
            }

            if kind.hasSuffix("D") {
                drawBambooFace(count: number, in: rect, context: context)
                return true
            }

            return false
        }

        /// 从内部牌型编码中提取数牌点数。
        private func mahjongNumber(for kind: String) -> Int? {
            guard let first = kind.first, let value = first.wholeNumberValue, 1...9 ~= value else {
                return nil
            }
            return value
        }

        /// 绘制萬字牌，上方显示数字，下方显示萬字。
        private func drawWanFace(number: Int, in rect: CGRect) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let numberText = mahjongDisplayText(for: "\(number)W").replacingOccurrences(of: "萬", with: "")
            let numberAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "PingFangSC-Semibold", size: 82) ?? UIFont.boldSystemFont(ofSize: 82),
                .foregroundColor: UIColor(red: 0.78, green: 0.06, blue: 0.06, alpha: 1),
                .paragraphStyle: paragraph
            ]
            let wanAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "PingFangSC-Semibold", size: 74) ?? UIFont.boldSystemFont(ofSize: 74),
                .foregroundColor: UIColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 1),
                .paragraphStyle: paragraph
            ]

            numberText.draw(in: CGRect(x: rect.minX + 26, y: rect.minY + 62, width: rect.width - 52, height: 88), withAttributes: numberAttributes)
            "萬".draw(in: CGRect(x: rect.minX + 26, y: rect.minY + 158, width: rect.width - 52, height: 88), withAttributes: wanAttributes)
        }

        /// 绘制筒子牌，使用圆圈阵列表现点数。
        private func drawDotFace(count: Int, in rect: CGRect, context: CGContext) {
            let positions = pipPositions(count: count, in: rect)
            for (index, point) in positions.enumerated() {
                drawDotPip(at: point, radius: 21, index: index, context: context)
            }
        }

        /// 绘制条子牌，使用竹条阵列表现点数。
        private func drawBambooFace(count: Int, in rect: CGRect, context: CGContext) {
            let positions = pipPositions(count: count, in: rect)
            for (index, point) in positions.enumerated() {
                drawBambooPip(at: point, index: index, context: context)
            }
        }

        /// 按常见麻将点位返回一到九的排布坐标。
        private func pipPositions(count: Int, in rect: CGRect) -> [CGPoint] {
            let left = rect.minX + rect.width * 0.30
            let centerX = rect.midX
            let right = rect.minX + rect.width * 0.70
            let top = rect.minY + rect.height * 0.28
            let middle = rect.midY
            let bottom = rect.minY + rect.height * 0.72

            switch count {
            case 1:
                return [CGPoint(x: centerX, y: middle)]
            case 2:
                return [CGPoint(x: left, y: top), CGPoint(x: right, y: bottom)]
            case 3:
                return [CGPoint(x: left, y: top), CGPoint(x: centerX, y: middle), CGPoint(x: right, y: bottom)]
            case 4:
                return [CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom)]
            case 5:
                return [CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: centerX, y: middle), CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom)]
            case 6:
                return [CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: left, y: middle), CGPoint(x: right, y: middle), CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom)]
            case 7:
                return [CGPoint(x: left, y: top), CGPoint(x: right, y: top), CGPoint(x: left, y: middle), CGPoint(x: centerX, y: middle), CGPoint(x: right, y: middle), CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom)]
            case 8:
                return [CGPoint(x: left, y: top), CGPoint(x: centerX, y: top), CGPoint(x: right, y: top), CGPoint(x: left, y: middle), CGPoint(x: right, y: middle), CGPoint(x: left, y: bottom), CGPoint(x: centerX, y: bottom), CGPoint(x: right, y: bottom)]
            default:
                return [CGPoint(x: left, y: top), CGPoint(x: centerX, y: top), CGPoint(x: right, y: top), CGPoint(x: left, y: middle), CGPoint(x: centerX, y: middle), CGPoint(x: right, y: middle), CGPoint(x: left, y: bottom), CGPoint(x: centerX, y: bottom), CGPoint(x: right, y: bottom)]
            }
        }

        /// 绘制单个筒子圆圈，使用外圈和内圈模拟传统筒子。
        private func drawDotPip(at point: CGPoint, radius: CGFloat, index: Int, context: CGContext) {
            context.saveGState()
            let outerColor = index.isMultiple(of: 2)
                ? UIColor(red: 0.08, green: 0.46, blue: 0.88, alpha: 1)
                : UIColor(red: 0.08, green: 0.58, blue: 0.22, alpha: 1)
            let innerColor = index == 4
                ? UIColor(red: 0.78, green: 0.06, blue: 0.06, alpha: 1)
                : UIColor(red: 0.98, green: 0.94, blue: 0.72, alpha: 1)

            outerColor.setFill()
            UIBezierPath(ovalIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)).fill()
            UIColor(red: 0.03, green: 0.18, blue: 0.18, alpha: 0.36).setStroke()
            UIBezierPath(ovalIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)).stroke()

            innerColor.setFill()
            UIBezierPath(ovalIn: CGRect(x: point.x - radius * 0.48, y: point.y - radius * 0.48, width: radius * 0.96, height: radius * 0.96)).fill()
            outerColor.setStroke()
            let innerRing = UIBezierPath(ovalIn: CGRect(x: point.x - radius * 0.30, y: point.y - radius * 0.30, width: radius * 0.60, height: radius * 0.60))
            innerRing.lineWidth = 3
            innerRing.stroke()
            context.restoreGState()
        }

        /// 绘制单个条子竹节图案。
        private func drawBambooPip(at point: CGPoint, index: Int, context: CGContext) {
            context.saveGState()
            let bodyRect = CGRect(x: point.x - 7, y: point.y - 30, width: 14, height: 60)
            let bodyPath = UIBezierPath(roundedRect: bodyRect, cornerRadius: 7)
            UIColor(red: 0.05, green: 0.54, blue: 0.22, alpha: 1).setFill()
            bodyPath.fill()

            UIColor(red: 0.02, green: 0.26, blue: 0.12, alpha: 0.70).setStroke()
            bodyPath.lineWidth = 2
            bodyPath.stroke()

            UIColor(red: 0.78, green: 0.06, blue: 0.06, alpha: index.isMultiple(of: 3) ? 0.95 : 0.36).setFill()
            UIBezierPath(roundedRect: CGRect(x: point.x - 10, y: point.y - 8, width: 20, height: 5), cornerRadius: 2.5).fill()
            UIBezierPath(roundedRect: CGRect(x: point.x - 10, y: point.y + 12, width: 20, height: 5), cornerRadius: 2.5).fill()
            context.restoreGState()
        }

        /// 绘制牌面四角装饰，让贴图更接近真实麻将牌。
        private func drawMahjongCornerMarks(in rect: CGRect, context: CGContext) {
            context.saveGState()
            UIColor(red: 0.05, green: 0.45, blue: 0.30, alpha: 0.34).setStroke()
            context.setLineWidth(4)

            let length: CGFloat = 28
            let inset: CGFloat = 18
            let points = [
                CGPoint(x: rect.minX + inset, y: rect.minY + inset),
                CGPoint(x: rect.maxX - inset, y: rect.minY + inset),
                CGPoint(x: rect.minX + inset, y: rect.maxY - inset),
                CGPoint(x: rect.maxX - inset, y: rect.maxY - inset)
            ]

            for point in points {
                let horizontalEndX = point.x < rect.midX ? point.x + length : point.x - length
                let verticalEndY = point.y < rect.midY ? point.y + length : point.y - length
                context.move(to: point)
                context.addLine(to: CGPoint(x: horizontalEndX, y: point.y))
                context.move(to: point)
                context.addLine(to: CGPoint(x: point.x, y: verticalEndY))
            }

            context.strokePath()
            context.restoreGState()
        }

        /// 根据选中、提示或错误状态更新发光、缩放和反馈动画。
        private func applyVisualState(_ tile: MahjongTile, to node: SCNNode) {
            let emission: UIColor
            let intensity: CGFloat
            if tile.isMismatched {
                emission = UIColor.systemRed
                intensity = 1.0
                playMismatchEffect(on: node)
            } else if tile.isSelected {
                emission = UIColor(red: 0.0, green: 0.92, blue: 1.0, alpha: 1.0)
                intensity = 1.25
            } else if tile.isHinted {
                emission = UIColor.systemGreen
                intensity = 0.85
            } else {
                emission = UIColor.black
                intensity = 0
            }

            node.scale = tile.isSelected || tile.isMismatched ? SCNVector3(1.18, 1.18, 1.18) : SCNVector3(1, 1, 1)
            applyEmission(to: node, color: emission, intensity: intensity)
        }

        /// 将发光效果应用到麻将根节点和牌面子节点。
        private func applyEmission(to node: SCNNode, color: UIColor, intensity: CGFloat) {
            node.geometry?.materials.forEach { material in
                material.emission.contents = color
                material.emission.intensity = intensity
            }
            node.childNodes.forEach { child in
                applyEmission(to: child, color: color, intensity: intensity)
            }
        }

        /// 播放错误选择的短促抖动动画。
        private func playMismatchEffect(on node: SCNNode) {
            guard node.action(forKey: "mismatchEffect") == nil else { return }
            let original = node.eulerAngles
            let shake = SCNAction.sequence([
                .rotateTo(x: CGFloat(original.x), y: CGFloat(original.y), z: -0.18, duration: 0.05),
                .rotateTo(x: CGFloat(original.x), y: CGFloat(original.y), z: 0.18, duration: 0.05),
                .rotateTo(x: CGFloat(original.x), y: CGFloat(original.y), z: -0.10, duration: 0.05),
                .rotateTo(x: CGFloat(original.x), y: CGFloat(original.y), z: CGFloat(original.z), duration: 0.05)
            ])
            node.runAction(shake, forKey: "mismatchEffect")
        }

        /// 创建麻将牌材质，使用翠绿色牌边和温润象牙牌体。
        private func tileMaterials(for tile: MahjongTile) -> [SCNMaterial] {
            let body = SCNMaterial()
            body.diffuse.contents = UIColor(red: 0.96, green: 0.88, blue: 0.66, alpha: 1)
            body.roughness.contents = 0.38
            body.metalness.contents = 0.02
            body.specular.contents = UIColor.white.withAlphaComponent(0.35)

            let edge = SCNMaterial()
            edge.diffuse.contents = UIColor(red: 0.05, green: 0.55, blue: 0.37, alpha: 1)
            edge.roughness.contents = 0.48
            edge.specular.contents = UIColor.white.withAlphaComponent(0.22)

            return [body, edge, body, edge, edge, edge]
        }

        /// 添加左右游戏区域的半透明背景板。
        private func addFieldBackground(x: Float, color: UIColor) {
            let plane = SCNPlane(width: 3.62, height: 12.80)
            plane.cornerRadius = 0.26
            plane.firstMaterial?.diffuse.contents = color
            plane.firstMaterial?.isDoubleSided = true
            plane.firstMaterial?.emission.contents = color.withAlphaComponent(0.45)

            let node = SCNNode(geometry: plane)
            node.position = SCNVector3(x, 0, -0.28)
            scene.rootNode.addChildNode(node)
        }

        /// 播放消除粒子特效。
        private func playRemovalEffect(at position: SCNVector3) {
            let particle = SCNParticleSystem()
            particle.birthRate = 700
            particle.particleLifeSpan = 0.35
            particle.emissionDuration = 0.04
            particle.spreadingAngle = 150
            particle.particleSize = 0.045
            particle.particleColor = UIColor.systemYellow
            particle.isAffectedByGravity = false

            let node = SCNNode()
            node.position = position
            node.addParticleSystem(particle)
            scene.rootNode.addChildNode(node)
            node.runAction(.sequence([.wait(duration: 0.5), .removeFromParentNode()]))
        }
    }
}
