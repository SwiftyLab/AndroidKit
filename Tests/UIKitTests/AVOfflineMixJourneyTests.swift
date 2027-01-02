import AVFoundation
import CoreMedia
import Foundation
import Testing

@Suite struct AVOfflineMixJourneyTests {
    private func configure(_ channel: any AVAudioMixing, gain: Float) {
        channel.volume = gain
        channel.pan = 1.5
        channel.renderingAlgorithm = .HRTF
        channel.sourceMode = .pointSource
        channel.pointSourceInHeadMode = .bypass
        channel.reverbBlend = 0.5
        channel.obstruction = -12
        channel.occlusion = -6
        channel.rate = 1.25
        channel.position = AVAudioMake3DPoint(-2, 1, 4)
        #expect(channel.volume == gain && channel.pan == 1)
        #expect(channel.renderingAlgorithm == .HRTF && channel.sourceMode == .pointSource)
        #expect(channel.pointSourceInHeadMode == .bypass && channel.reverbBlend == 0.5)
        #expect(channel.obstruction == -12 && channel.occlusion == -6 && channel.rate == 1.25)
        #expect(channel.position.x == -2 && channel.position.y == 1 && channel.position.z == 4)
        channel.pan = 0
        channel.rate = 1
    }

    @Test func graphRoutingSeparatesNodeSettingsFromEachDestination() throws {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let player = AVAudioPlayerNode()
        let source = AVAudioSourceNode(format: format) { _, _, _, _ in noErr }
        let mixer = AVAudioMixerNode()
        let main = engine.mainMixerNode
        let input = engine.inputNode
        let output = engine.outputNode
        #expect(input.numberOfInputs == 0 && output.numberOfOutputs == 0)
        #expect(input.inputFormat(forBus: 0) == input.outputFormat(forBus: 0))
        #expect(source.numberOfInputs == 0 && player.numberOfInputs == 0)
        #expect(mixer.numberOfInputs > 3 && mixer.nextAvailableInputBus == 0)
        for node in [player, source, mixer] as [AVAudioNode] {
            engine.attach(node)
            #expect(node.engine === engine && node.numberOfOutputs == 1)
            #expect(node.name(forInputBus: 0) == nil && node.name(forOutputBus: 0) == nil)
            #expect(node.latency >= 0 && node.outputPresentationLatency >= 0)
        }
        #expect(!input.setManualRenderingInputPCMFormat(format) { _ in nil })
        try input.setVoiceProcessingEnabled(true)
        #expect(input.isVoiceProcessingEnabled && input.presentationLatency >= 0)
        try input.setVoiceProcessingEnabled(false)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 64)
        defer { engine.disableManualRenderingMode() }
        #expect(output.outputFormat(forBus: 0) == format)
        try engine.connectNode(mixer, to: main, format: format)
        try engine.connectNode(player, to: mixer, fromBus: 0, toBus: 0, format: format)
        try engine.connectNode(input, to: mixer, fromBus: 0, toBus: 1, format: format)
        let send = AVAudioConnectionPoint(node: mixer, bus: 2)
        let direct = AVAudioConnectionPoint(node: main, bus: 1)
        try engine.connectNode(source, to: [send, direct], fromBus: 0, format: format)
        #expect(mixer.nextAvailableInputBus == 3)
        #expect(engine.outputConnectionPoints(for: source, outputBus: 0).count == 2)
        #expect(player.outputFormat(forBus: 0) == mixer.inputFormat(forBus: 0))
        let channels: [any AVAudioMixing] = [player, input, source, mixer]
        for (index, channel) in channels.enumerated() {
            let bus = index == 3 ? 0 : index
            let destination = try #require(channel.destination(forMixer: index == 3 ? main : mixer, bus: bus))
            #expect(destination.connectionPoint.bus == bus)
            #expect(destination.destination(forMixer: mixer, bus: bus) == nil)
            configure(channel, gain: 0.75)
            configure(destination, gain: 0.25)
            #expect(channel.volume == 0.75 && destination.volume == 0.25)
        }
        #expect(source.destination(forMixer: main, bus: 1)?.volume == 1)
        engine.disconnectNodeInput(mixer, bus: 1)
        #expect(mixer.nextAvailableInputBus == 1 && input.destination(forMixer: mixer, bus: 1) == nil)
        engine.disconnectNodeOutput(source, bus: 0)
        #expect(engine.outputConnectionPoints(for: source, outputBus: 0).isEmpty)
        engine.detach(source)
        #expect(source.engine == nil)
    }

    @Test func manualInputAndSourceAreMixedWhileSinkReceivesDrySignal() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        let input = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8))
        let output = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8))
        input.frameLength = 8
        output.frameLength = 8
        for i in 0..<8 { input.floatChannelData?[0][i] = Float(i) / 16 }
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 8)
        #expect(engine.isInManualRenderingMode && engine.manualRenderingMode == .offline)
        #expect(engine.manualRenderingMaximumFrameCount == 8)
        let mic = engine.inputNode
        let installed = mic.setManualRenderingInputPCMFormat(format) { _ in input.audioBufferList }
        try #require(installed)
        var dry: [Float] = []
        let sink = AVAudioSinkNode { _, frames, list in
            if let data = list.pointee.mBuffers.mData?.assumingMemoryBound(to: Float.self) {
                dry = Array(UnsafeBufferPointer(start: data, count: Int(frames)))
            }
            return noErr
        }
        let source = AVAudioSourceNode(format: format) { _, _, frames, list in
            let channel = list.pointee.mBuffers.mData?.assumingMemoryBound(to: Float.self)
            for i in 0..<Int(frames) { channel?[i] = 0.25 }
            return noErr
        }
        engine.attach(sink)
        engine.attach(source)
        #expect(sink.numberOfInputs == 1 && sink.numberOfOutputs == 0)
        let mixer = engine.mainMixerNode
        engine.connect(mic, to: [.init(node: mixer, bus: 0), .init(node: sink, bus: 0)], fromBus: 0, format: format)
        engine.connect(source, to: mixer, format: format)
        source.volume = 0.5
        mixer.installAudioTap(onBus: 0, bufferSize: 64, format: format) { _, _ in }
        defer { mixer.removeTap(onBus: 0) }
        let render = engine.manualRenderingBlock
        var status: OSStatus = 0
        #expect(render(8, output.mutableAudioBufferList, &status) == .error && status != noErr)
        engine.prepare()
        try engine.start()
        defer { engine.stop() }
        #expect(engine.isRunning)
        let rendered = render(8, output.mutableAudioBufferList, &status)
        try #require(rendered == .success && status == noErr)
        #expect(dry == (0..<8).map { Float($0) / 16 })
        #expect((0..<8).map { output.floatChannelData![0][$0] } == dry.map { $0 + 0.125 })
        #expect(engine.manualRenderingSampleTime == 8)
        engine.pause()
        #expect(!engine.isRunning)
        engine.reset()
        #expect(engine.manualRenderingSampleTime == 0)
        engine.disableManualRenderingMode()
        #expect(!engine.isInManualRenderingMode)
        #expect(render(8, output.mutableAudioBufferList, &status) == .error)
    }

    @Test func orientationAndClockConversionsUseTheSameAudioReference() throws {
        let original = AVAudio3DVectorOrientation()
        let rotated = AVAudioMake3DVectorOrientation(AVAudioMake3DVector(1, 0, 0), original.up)
        let rotation = AVAudioMake3DAngularOrientation(90, 0, 0)
        #expect(original.forward.z == -1 && rotated.forward.x == 1 && rotated.up.y == 1)
        #expect(rotation.yaw == 90 && rotation.pitch == AVAudio3DAngularOrientation().pitch)
        let anchor = AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: 2), sampleTime: 48000, atRate: 48000)
        let next = try #require(AVAudioTime(sampleTime: 72000, atRate: 48000).extrapolateTime(fromAnchor: anchor))
        #expect(AVAudioTime.seconds(forHostTime: next.hostTime) == 2.5)
        let back = try #require(AVAudioTime(hostTime: next.hostTime).extrapolateTime(fromAnchor: anchor))
        var stamp = back.audioTimeStamp
        let restored = AVAudioTime(audioTimeStamp: &stamp, sampleRate: 48000)
        #expect(restored.sampleTime == 72000 && restored.hostTime == next.hostTime)
        #expect(restored.isHostTimeValid && restored.isSampleTimeValid)
        #expect(AVAudioTime(hostTime: 0).extrapolateTime(fromAnchor: AVAudioTime(hostTime: 1)) == nil)
    }

    @Test func effectRackIdentifiesItsProcessorsAfterReset() {
        let rack: [AVAudioUnit] = [AVAudioUnitEQ(), AVAudioUnitReverb(), AVAudioUnitDelay(), AVAudioUnitDistortion(),
                                   AVAudioUnitVarispeed(), AVAudioUnitTimePitch()]
        for effect in rack {
            effect.reset()
            #expect(effect.version > 0 && !effect.manufacturerName.isEmpty)
        }
        #expect(rack.map(\.name) == ["Equalizer", "Reverb", "Delay", "Distortion", "Varispeed", "TimePitch"])
    }
}
