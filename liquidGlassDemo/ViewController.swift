//
//  ViewController.swift
//  liquidGlassDemo
//
//  Created by likaixiang on 2026/4/13.
//

import UIKit
import MetalKit

class ViewController: UIViewController {
    
    struct Uniforms {
        var resolution: SIMD2<Float>
    }
    
    private var mtkView: MTKView!
    private var device: MTLDevice!
    private var commandQueue: MTLCommandQueue!
    private var pipelineState: MTLRenderPipelineState!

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
    }
    
    private func setupMTKView() {
        let mtkView = MTKView(frame: view.bounds, device: device)
        mtkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mtkView.clearColor = MTLClearColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1.0)
        mtkView.delegate = self
        mtkView.preferredFramesPerSecond = 60
        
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
        ))
        
        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    
}
