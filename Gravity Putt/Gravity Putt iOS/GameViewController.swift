//
//  GameViewController.swift
//  Gravity Putt iOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import UIKit
import SpriteKit

class GameViewController: UIViewController {

    // MARK: - Properties -

    #if DEBUG && targetEnvironment(simulator)
    private(set) var scene = StoreScreenshotScene.make() ?? SaveUtility.loadScene()
    #else
    private(set) var scene = SaveUtility.loadScene()
    #endif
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
            self.updateViewport()
            self.skView.presentScene(next)
        }
        view.backgroundColor = CourseSky.background
        view.addSubview(skView)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateViewport()

        presentSceneIfReady()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        presentSceneIfReady()
    }

    private func presentSceneIfReady() {
        guard skView.scene == nil, view.bounds.width > 0, view.bounds.height > 0,
              let screen = view.window?.windowScene?.screen else { return }
        skView.preferredFramesPerSecond = screen.maximumFramesPerSecond
        skView.presentScene(scene)
        UIView.animate(withDuration: 0.2) {
            self.skView.alpha = 1
        }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateViewport()
    }

    private func updateViewport() {
        skView.frame = view.bounds
        scene.updateViewport(viewSize: view.bounds.size,
                             safeArea: view.bounds.inset(by: view.safeAreaInsets))
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .landscape
    }

    override var prefersStatusBarHidden: Bool {
        return true
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        return true
    }
}
