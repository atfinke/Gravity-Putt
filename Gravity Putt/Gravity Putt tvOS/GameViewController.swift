//
//  GameViewController.swift
//  Gravity Putt tvOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

    private(set) var scene = SaveUtility.loadScene()
    let skView: SKView = {
        let view = SKView()
        view.ignoresSiblingOrder = true

        #if DEBUG
        if !UserDefaults.standard.bool(forKey: "FASTLANE_SNAPSHOT") {
            view.showsFPS = true
            view.showsNodeCount = true
            view.showsDrawCount = true
        }
        #endif

        view.alpha = 0
        return view
    }()

    // MARK: - View Life Cycle -

    override func viewDidLoad() {
        super.viewDidLoad()
        scene.presentingController = self
        scene.replaceScene = { [weak self] next in
            guard let self = self else { return }
            self.scene = next
            next.updateViewport(viewSize: self.view.bounds.size,
                                safeArea: self.view.bounds.inset(by: self.view.safeAreaInsets))
            self.skView.presentScene(next)
        }
        view.backgroundColor = CourseSky.background

        let recognizer = UITapGestureRecognizer(target: self, action: #selector(pressedPlayPause))
        recognizer.allowedPressTypes = [NSNumber(value: UIPress.PressType.playPause.rawValue)]
        view.addGestureRecognizer(recognizer)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        skView.frame = view.bounds
        scene.updateViewport(viewSize: view.bounds.size, safeArea: view.bounds.inset(by: view.safeAreaInsets))
        view.addSubview(skView)
        if let screen = view.window?.windowScene?.screen {
            skView.preferredFramesPerSecond = screen.maximumFramesPerSecond
        }
        skView.presentScene(scene)

        UIView.animate(withDuration: 0.2) {
            self.skView.alpha = 1
        }
    }

    @objc
    func pressedPlayPause() {
        scene.showLeaderboard()
    }

}
