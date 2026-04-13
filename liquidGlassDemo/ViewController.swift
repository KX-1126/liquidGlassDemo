//
//  ViewController.swift
//  liquidGlassDemo
//
//  Created by likaixiang on 2026/4/13.
//

import UIKit
import MetalKit

class ViewController: UIViewController {
    
    struct Vertex {
        var position: SIMD2<Float>
        var color: SIMD4<Float>
    }
    
    private var mtkView: MTKView!
    private var device: MTLDevice!
    private var commandQueue: MTLCommandQueue!
    private var pipelineState: MTLRenderPipelineState!
    private var vertexBuffer: MTLBuffer!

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
        setupVertices()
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
        
        let vertexFunction = library.makeFunction(name: "vertex_main")
        let fragmentFunction = library.makeFunction(name: "fragment_main")
        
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
    
    private func setupVertices() {
        let vertices: [Vertex] = [
            Vertex(position: [ 0.0,  0.6], color: [1.0, 0.0, 0.0, 1.0]), // 上
            Vertex(position: [-0.6, -0.6], color: [0.0, 1.0, 0.0, 1.0]), // 左下
            Vertex(position: [ 0.6, -0.6], color: [0.0, 0.0, 1.0, 1.0])  // 右下
        ]
        
        let length = MemoryLayout<Vertex>.stride * vertices.count
        vertexBuffer = device.makeBuffer(bytes: vertices, length: length, options: [])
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
        
        encoder.setRenderPipelineState(pipelineState)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
    
    
}
