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

    // MARK: - State Machine
    private enum AnimationState {
        case merged       // idle: fully merged
        case splitting    // animating: splitting apart
        case split        // idle: fully split
        case merging      // animating: merging back
    }
    private var animState: AnimationState = .merged
    /// Split progress: 0 = fully merged, 1 = fully split
    private var splitProgress: Float = 0.0
    /// Progress increment per frame (1.0 / (duration * 60fps))
    private let animSpeed: Float = 1.0 / (0.8 * 60)
    
    // MARK: - UI
    private var controlPanel: UIView!
    private var mergeButton: UIButton!
    private var splitButton: UIButton!
    
    // MARK: - Icon Overlay
    private var iconOverlay: UIView!
    private var ellipsisIcon: UIImageView!   // shown when merged
    private var editIcon: UIImageView!       // shown on left ball when split
    private var settingsIcon: UIImageView!   // shown on right ball when split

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
        setupIconOverlay()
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
    
    // MARK: - Icon Overlay
    
    private func setupIconOverlay() {
        iconOverlay = UIView(frame: mtkView.bounds)
        iconOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        iconOverlay.isUserInteractionEnabled = true  // allow subviews to receive taps
        mtkView.addSubview(iconOverlay)
        
        let config = UIImage.SymbolConfiguration(pointSize: 28, weight: .medium)
        ellipsisIcon = makeIconImageView(symbol: "ellipsis", config: config)
        editIcon     = makeIconImageView(symbol: "square.and.pencil", config: config)
        settingsIcon = makeIconImageView(symbol: "gearshape", config: config)
        
        // hide split icons initially
        editIcon.alpha     = 0
        settingsIcon.alpha = 0
        
        // tap ellipsis to trigger split
        ellipsisIcon.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(onEllipsisTapped))
        ellipsisIcon.addGestureRecognizer(tap)
        
        iconOverlay.addSubview(ellipsisIcon)
        iconOverlay.addSubview(editIcon)
        iconOverlay.addSubview(settingsIcon)
    }
    
    private func makeIconImageView(symbol: String, config: UIImage.SymbolConfiguration) -> UIImageView {
        let image = UIImage(systemName: symbol, withConfiguration: config)
        let iv = UIImageView(image: image)
        iv.tintColor = .black
        iv.contentMode = .center
        iv.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        return iv
    }
    
    /// Converts shader NDC position (aspect-corrected) to MTKView screen coordinates.
    private func ballToScreen(_ position: SIMD2<Float>) -> CGPoint {
        let size = mtkView.bounds.size
        guard size.width > 0, size.height > 0 else { return .zero }
        // inverse of: p.x = (uv.x*2-1)*aspect, p.y = uv.y*2-1
        let aspect = Float(size.width / size.height)
        let uvX = CGFloat(position.x / aspect + 1) / 2
        let uvY = CGFloat(position.y + 1) / 2
        return CGPoint(x: uvX * size.width, y: uvY * size.height)
    }
    
    private func updateIconPositions() {
        let rightPos = ballToScreen(balls[1].position)  // fixed right ball
        let leftPos  = ballToScreen(balls[0].position)  // splitting left ball
        
        ellipsisIcon.center = rightPos
        editIcon.center     = leftPos
        settingsIcon.center = rightPos
        
        let t = CGFloat(splitProgress)
        
        // fade out ellipsis with increasing blur
        ellipsisIcon.alpha = 1 - t
        let blurRadius = Double(t) * 10.0
        if let blurFilter = CIFilter(name: "CIGaussianBlur") {
            blurFilter.setValue(blurRadius, forKey: kCIInputRadiusKey)
            ellipsisIcon.layer.filters = blurRadius > 0.1 ? [blurFilter] : []
        }
        
        // new icons fade in only after splitProgress > 0.7
        let newT = max(0, (t - 0.7) / 0.3)
        editIcon.alpha     = newT
        settingsIcon.alpha = newT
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
    
    @objc private func onEllipsisTapped() {
        onSplitTapped()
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
        // advance animation progress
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
        updateIconPositions()
        mtkView.draw()
    }
    
    /// Cubic ease-in-out curve.
    private func easeInOut(_ t: Float) -> Float {
        return t * t * (3 - 2 * t)
    }
    
    private func updateBalls() {
        let easedT = easeInOut(splitProgress)
        
        // right ball stays fixed; balls are shifted up (Y = 0.15)
        let fixedX: Float = 0.14
        let fixedY: Float = 0.15
        balls[1].position = SIMD2<Float>(fixedX, fixedY)
        
        // left ball travels from the fixed point to the left
        let maxOffset: Float = 0.28
        balls[0].position = SIMD2<Float>(fixedX - maxOffset * easedT, fixedY)
        
        // compensate for the boundary inflation caused by smooth_min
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
