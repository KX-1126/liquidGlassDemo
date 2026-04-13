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
    private var startTime: CFTimeInterval = 0
    
    private let ballCount = 2
    private var balls: [BallData] = []
    private var ballBuffer: MTLBuffer!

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
        setupDisplayLink()
    }
    
    private func setupMTKView() {
        let mtkView = MTKView(frame: view.bounds, device: device)
        mtkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mtkView.clearColor = MTLClearColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1.0)
        mtkView.delegate = self
        mtkView.preferredFramesPerSecond = 60
        
        mtkView.isPaused = true
        
        self.view.addSubview(mtkView)
        self.mtkView = mtkView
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
            BallData(position: SIMD2<Float>(-0.12, 0.0), radius: 0.1),
            BallData(position: SIMD2<Float>( 0.12, 0.0), radius: 0.1)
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
        startTime = CACurrentMediaTime()
        
        let displayLink = CADisplayLink(target: self, selector: #selector(step))
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }
    
    @objc private func step() {
        let time = Float(CACurrentMediaTime() - startTime)
        
        updateBalls(time: time)
        uploadBallsToGPU()
        
        mtkView.draw()
    }
    
    private func updateBalls(time: Float) {
        let offset = 0.16 * sin(time)
        
        balls[0].position = SIMD2<Float>(-0.12 + offset, 0.0)
        balls[1].position = SIMD2<Float>(0.12  - offset, 0.0)
        
        balls[0].radius = 0.1
        balls[1].radius = 0.1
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
            Float(view.drawableSize.height)
        ), ballCount: UInt32(ballCount), smoothK: 0.18)
        
        encoder.setRenderPipelineState(pipelineState)
        
        encoder.setFragmentBuffer(ballBuffer, offset: 0, index: 0)
        
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    
}
