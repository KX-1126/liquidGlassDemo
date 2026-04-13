//
//  ViewController.swift
//  liquidGlassDemo
//
//  Created by likaixiang on 2026/4/13.
//

import UIKit
import MetalKit

class ViewController: UIViewController {
    
    struct BallData {
        var position: SIMD2<Float>
        var radius: Float
        var padding: Float = 0
    }
    
    struct Uniforms {
        var resolution: SIMD2<Float>
        var ballCount: UInt32
        var smoothK: Float
    }
    
    private var mtkView: MTKView!
    private var device: MTLDevice!
    private var commandQueue: MTLCommandQueue!
    private var pipelineState: MTLRenderPipelineState!
    
    private var displayLink: CADisplayLink?
    
    private let ballCount = 2
    private var balls: [BallData] = []
    private var ballBuffer: MTLBuffer!
    
    private let smoothK: Float = 0.18
    private let originalRadius: Float = 0.1

    // MARK: - 状态机
    private enum AnimationState {
        case merged       // 静止：合并态
        case splitting    // 动画中：分裂
        case split        // 静止：分离态
        case merging      // 动画中：融合
    }
    private var animState: AnimationState = .merged
    /// 分裂进度 0 = 完全合并，1 = 完全分离
    private var splitProgress: Float = 0.0
    /// 每帧推进速度（1.0 / (动画时长 * 60fps)）
    private let animSpeed: Float = 1.0 / (0.8 * 60)
    
    // MARK: - UI
    private var controlPanel: UIView!
    private var mergeButton: UIButton!
    private var splitButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .clear
        // Do any additional setup after loading the view.
        
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("metal not supported")
        }
        
        self.device = device
        self.commandQueue = device.makeCommandQueue()
        
        setupMTKView()
        setupPipeline()
        setupBalls()
        setupControlPanel()
        setupDisplayLink()
    }
    
    private func setupMTKView() {
        let controlPanelHeight: CGFloat = 120
        let metalFrame = CGRect(x: 0, y: 0,
                                width: view.bounds.width,
                                height: view.bounds.height - controlPanelHeight)
        let mtkView = MTKView(frame: metalFrame, device: device)
        mtkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mtkView.clearColor = MTLClearColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1.0)
        mtkView.delegate = self
        mtkView.preferredFramesPerSecond = 60
        mtkView.isPaused = true
        self.view.addSubview(mtkView)
        self.mtkView = mtkView
    }
    
    private func setupControlPanel() {
        let panelHeight: CGFloat = 120
        let panelY = view.bounds.height - panelHeight
        
        controlPanel = UIView(frame: CGRect(x: 0, y: panelY,
                                            width: view.bounds.width, height: panelHeight))
        controlPanel.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        controlPanel.backgroundColor = UIColor(white: 0.12, alpha: 1.0)
        view.addSubview(controlPanel)
        
        let buttonWidth: CGFloat = 120
        let buttonHeight: CGFloat = 44
        let spacing: CGFloat = 20
        let totalWidth = buttonWidth * 2 + spacing
        let startX = (view.bounds.width - totalWidth) / 2
        let buttonY: CGFloat = (panelHeight - buttonHeight) / 2
        
        mergeButton = makeButton(title: "Merge", x: startX, y: buttonY,
                                 width: buttonWidth, height: buttonHeight)
        mergeButton.addTarget(self, action: #selector(onMergeTapped), for: .touchUpInside)
        controlPanel.addSubview(mergeButton)
        
        splitButton = makeButton(title: "Split", x: startX + buttonWidth + spacing, y: buttonY,
                                 width: buttonWidth, height: buttonHeight)
        splitButton.addTarget(self, action: #selector(onSplitTapped), for: .touchUpInside)
        controlPanel.addSubview(splitButton)
        
        updateButtonStates()
    }
    
    private func makeButton(title: String, x: CGFloat, y: CGFloat,
                            width: CGFloat, height: CGFloat) -> UIButton {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: x, y: y, width: width, height: height)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.backgroundColor = UIColor(white: 0.25, alpha: 1.0)
        button.setTitleColor(.white, for: .normal)
        button.setTitleColor(UIColor(white: 0.5, alpha: 1.0), for: .disabled)
        button.layer.cornerRadius = 10
        return button
    }
    
    private func updateButtonStates() {
        mergeButton.isEnabled = (animState == .split)
        splitButton.isEnabled = (animState == .merged)
    }
    
    @objc private func onMergeTapped() {
        guard animState == .split else { return }
        animState = .merging
        updateButtonStates()
    }
    
    @objc private func onSplitTapped() {
        guard animState == .merged else { return }
        animState = .splitting
        updateButtonStates()
    }
    
    private func setupPipeline() {
        guard let library = device.makeDefaultLibrary() else {
            fatalError("can not load metal lib")
        }
        
        let vertexFunction = library.makeFunction(name: "vertex_sdf_main")
        let fragmentFunction = library.makeFunction(name: "fragment_sdf_main")
        
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat
        
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            fatalError("create pipeline state failed")
        }
    }
    
    private func setupBalls() {
        balls = [
            BallData(position: SIMD2<Float>(0.14, 0.15), radius: originalRadius),
            BallData(position: SIMD2<Float>(0.14, 0.15), radius: originalRadius)
        ]
        
        let bufferLength = MemoryLayout<BallData>.stride * ballCount
        guard let ballBuffer = device.makeBuffer(length: bufferLength, options: .storageModeShared) else {
            fatalError("can not create ball buffer")
        }
        
        self.ballBuffer = ballBuffer
        
        uploadBallsToGPU()
    }
    
    private func uploadBallsToGPU() {
        let pointer = ballBuffer.contents().bindMemory(to: BallData.self, capacity: ballCount)
        pointer.update(from: balls, count: ballCount)
    }
    
    private func setupDisplayLink() {
        let displayLink = CADisplayLink(target: self, selector: #selector(step))
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }
    
    @objc private func step() {
        // 推进动画进度
        switch animState {
        case .splitting:
            splitProgress = min(splitProgress + animSpeed, 1.0)
            if splitProgress >= 1.0 {
                animState = .split
                updateButtonStates()
            }
        case .merging:
            splitProgress = max(splitProgress - animSpeed, 0.0)
            if splitProgress <= 0.0 {
                animState = .merged
                updateButtonStates()
            }
        default:
            break
        }
        
        updateBalls()
        uploadBallsToGPU()
        mtkView.draw()
    }
    
    /// 三次 easeInOut 缓动
    private func easeInOut(_ t: Float) -> Float {
        return t * t * (3 - 2 * t)
    }
    
    private func updateBalls() {
        let easedT = easeInOut(splitProgress)
        
        // 右球固定，球整体上移（Y = 0.15）
        let fixedX: Float = 0.14
        let fixedY: Float = 0.15
        balls[1].position = SIMD2<Float>(fixedX, fixedY)
        
        // 左球从右球位置分裂到左侧
        let maxOffset: Float = 0.44
        balls[0].position = SIMD2<Float>(fixedX - maxOffset * easedT, fixedY)
        
        // 补偿 smooth_min 导致的膨胀
        let centerDistance = simd_length(balls[1].position - balls[0].position)
        let gap = centerDistance - 2 * originalRadius
        let h = max(smoothK - max(gap, 0), 0) / smoothK
        let compensation = h * h * h * smoothK / 6.0
        
        balls[0].radius = originalRadius - compensation
        balls[1].radius = originalRadius - compensation
    }
}

extension ViewController: MTKViewDelegate {
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        print("drawable size will change to \(size)")
    }
    
    func draw(in view: MTKView) {
        guard let commandQueue,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let renderPassDescriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }
        
        var uniforms = Uniforms(resolution: SIMD2<Float>(
            Float(view.drawableSize.width),
            Float(view.drawableSize.height)), ballCount: UInt32(ballCount), smoothK: smoothK)
        
        encoder.setRenderPipelineState(pipelineState)
        
        encoder.setFragmentBuffer(ballBuffer, offset: 0, index: 0)
        
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
