// Developer-only offscreen replay. See README.md for the macOS build command.
// The clock is synthetic. This measures renderer cost, not display frame rate.
import AppKit
import Metal
import SpriteKit

private func footprintMiB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<natural_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { ptr in
        ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return Double(info.phys_footprint) / 1_048_576
}

// Fixed holes, including colors from outside the current palette as in an older save.
private func level(_ index: Int) -> LevelNode {
    let colors = [
        SKColor(red: 0.42, green: 0.32, blue: 1, alpha: 1),
        SKColor(red: 1, green: 0.21, blue: 0.39, alpha: 1),
        SKColor(red: 1, green: 0.60, blue: 0.12, alpha: 1),
        SKColor(red: 0.12, green: 0.55, blue: 1, alpha: 1)
    ]
    let first = index == 0
    let layout: [(CGFloat, CGFloat, CGFloat)] = first
        ? [(-30, -135, 84)]
        : [(-44, -54, 86), (53, 272, 50), (-198, -438, 84), (97, -245, 47)]
    var planets = [Planet: SKCircleRect]()
    for ((x, y, radius), color) in zip(layout, colors) {
        planets[Planet(radius: radius, color: color)] = SKCircleRect(centerX: x, centerY: y, radius: radius)
    }
    let start = first ? CGPoint(x: -345, y: 72) : CGPoint(x: -365, y: 130)
    let goal = first ? CGPoint(x: 290, y: -12) : CGPoint(x: 295, y: -135)
    let origin = first ? CGPoint.zero : CGPoint(x: 655 + (index - 1) * 660, y: -142 - (index - 1) * 265)
    return LevelNode(number: index + 1, position: origin,
                     goalRectLocalSpace: SKCircleRect(center: goal, radius: Design.goalRadius),
                     startRectLocalSpace: SKCircleRect(center: start, radius: Design.goalRadius),
                     localSpacePlanets: planets)
}

private func replay(_ scene: GameScene, frame: Int, fps: Int) {
    let t = Double(frame) / Double(fps)
    if frame == fps || frame == 7 * fps { scene.setTargeting(startLocation: .zero) }
    if (fps..<(2 * fps)).contains(frame) || ((7 * fps)..<(8 * fps)).contains(frame) {
        let x = t < 2 ? -200 * (t - 1) : -140 * (t - 7)
        scene.setTargeting(pullBackLocation: CGPoint(x: x, y: 70 * sin(t * 6.28318)))
    }
    if frame == 2 * fps { scene.finishedTargeting(pullBackLocation: CGPoint(x: -200, y: 0)) }
    if frame == 8 * fps { scene.finishedTargeting(pullBackLocation: CGPoint(x: -139, y: 0)) }
    if frame == 12 * fps { precondition(scene.gameStats.aces == 2, "Both replay shots must sink") }
}

@main
struct GraphicsCheck {
    static func main() {
        let args = CommandLine.arguments
        guard (args.count == 3 || (args.count == 4 && args[3] == "--stress")),
              ["phone", "tablet"].contains(args[1]), let fps = Int(args[2]),
              [30, 60, 80, 90, 120].contains(fps) else {
            print("Usage: graphics-check phone|tablet 30|60|80|90|120 [--stress]")
            exit(1)
        }
        _ = NSApplication.shared
        let stress = args.count == 4
        let phone = args[1] == "phone"
        let width = phone ? 2868 : 2752
        let height = phone ? 1320 : 2064
        let scale = phone ? 3 : 2
        let viewport = CGRect(x: 0, y: 0, width: width, height: height)
        let points = CGRect(x: 0, y: 0, width: width / scale, height: height / scale)
        let device = MTLCreateSystemDefaultDevice()!
        let queue = device.makeCommandQueue()!
        let texture = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                               width: width, height: height, mipmapped: false)
        texture.usage = [.renderTarget, .shaderRead]
        texture.storageMode = .shared
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = device.makeTexture(descriptor: texture)!
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        let renderer = SKRenderer(device: device)
        renderer.ignoresSiblingOrder = true
        let start = CACurrentMediaTime()
        let scene: GameScene = autoreleasepool {
            let game = GameScene()
            if stress {
                let isolated = UserDefaults(suiteName: "GravityPutt.Check.\(UUID().uuidString)")!
                isolated.register(defaults: [Store.identifier: true])
                game.store = Store(defaults: isolated)
            }
            game.updateViewport(viewSize: points.size, safeArea: points)
            game.levels = (0..<3).map(level)
            game.setupScene()
            renderer.scene = game
            return game
        }
        let setup = (CACurrentMediaTime() - start) * 1000
        var cpu = [Double](), gpu = [Double]()
        var peak = 0.0, metal = 0.0
        let frames = fps * (stress ? 245 : 13)
        for frame in 0..<frames {
            autoreleasepool {
                let begin = CACurrentMediaTime()
                replay(scene, frame: frame, fps: fps)
                // Once the shots are complete, exercise loading and retiring holes.
                if stress && frame >= fps * 12 && frame % (fps * 2) == 0 && scene.canPlay {
                    scene.gameStats.hitShot(power: 30)
                    scene.moveToNextLevel()
                }
                let command = queue.makeCommandBuffer()!
                renderer.update(atTime: 100 + Double(frame) / Double(fps))
                renderer.render(withViewport: viewport, commandBuffer: command, renderPassDescriptor: pass)
                command.commit()
                let submitted = CACurrentMediaTime()
                command.waitUntilCompleted()
                precondition(command.status == .completed)
                // Omit warm-up and the time after the second shot reaches the cup.
                if (fps..<(11 * fps)).contains(frame) {
                    cpu.append((submitted - begin) * 1000)
                    gpu.append((command.gpuEndTime - command.gpuStartTime) * 1000)
                    peak = max(peak, footprintMiB())
                    metal = max(metal, Double(device.currentAllocatedSize) / 1_048_576)
                }
                if stress && frame % fps == 0 {
                    precondition(scene.levels.count <= 3 && scene.planetNodesWorldSpace.count <= 4)
                    precondition(scene.starDepthNodes.count == 3 && scene.trail.children.count <= ShotTrail.capacity)
                }
            }
        }
        let completed = scene.gameStats.holeStats.count
        precondition(!stress || completed >= 115, "Stress run stopped advancing")
        func p95(_ values: [Double]) -> Double {
            values.sorted()[Int(ceil(Double(values.count) * 0.95)) - 1]
        }
        print("\(device.name) · \(width)×\(height) · \(fps) Hz simulated · \(frames) frames · \(completed) holes")
        print(String(format: "Setup %.1f ms | p95 update + encode %.3f ms | p95 GPU %.3f ms", setup, p95(cpu), p95(gpu)))
        print(String(format: "Peak during shots %.1f MiB footprint | %.1f MiB Metal", peak, metal))
    }
}
