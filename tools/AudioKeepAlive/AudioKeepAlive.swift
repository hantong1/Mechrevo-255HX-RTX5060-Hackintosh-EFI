import Cocoa
import CoreAudio
import AudioToolbox

final class AudioKeepAliveController {
    private var audioUnit: AudioComponentInstance?
    private var isRunning = false
    private var screenAsleep = false
    private var systemAsleep = false
    private var pendingUpdateWorkItem: DispatchWorkItem?
    private var phase: Double = 0.0
    private var sampleRate: Double = 48000.0

    // Sub-audible 15 Hz sine wave at -94 dBFS (amplitude 2e-5):
    // Completely inaudible on laptop speakers (below acoustic cutoff & noise floor),
    // yet non-zero in 24-bit PCM (~167 LSB) to prevent hardware Class-D amp Zero-Detect auto-mute.
    private static let renderCallback: AURenderCallback = {
        (inRefCon, _, _, _, inNumberFrames, ioData) -> OSStatus in
        let controller = Unmanaged<AudioKeepAliveController>.fromOpaque(inRefCon).takeUnretainedValue()
        guard let ioData = ioData else { return noErr }
        let abl = UnsafeMutableAudioBufferListPointer(ioData)
        let frames = Int(inNumberFrames)
        let amp: Float = 0.00002
        let phaseStep = 2.0 * Double.pi * 15.0 / controller.sampleRate
        var localPhase = controller.phase

        for buf in abl {
            guard let ptr = buf.mData else { continue }
            let samples = ptr.assumingMemoryBound(to: Float.self)
            var p = localPhase
            for i in 0..<frames {
                samples[i] = Float(sin(p)) * amp
                p += phaseStep
                if p >= 2.0 * Double.pi {
                    p -= 2.0 * Double.pi
                }
            }
        }

        localPhase += phaseStep * Double(frames)
        controller.phase = localPhase.truncatingRemainder(dividingBy: 2.0 * Double.pi)
        return noErr
    }

    private static let defaultDeviceChanged: AudioObjectPropertyListenerProc = {
        (_, _, _, clientData) -> OSStatus in
        guard let clientData = clientData else { return noErr }
        let controller = Unmanaged<AudioKeepAliveController>.fromOpaque(clientData).takeUnretainedValue()
        controller.scheduleUpdate(delay: 0.3)
        return noErr
    }

    func start() {
        registerWorkspaceNotifications()
        registerAudioDeviceListener()
        scheduleUpdate(delay: 0.1)
    }

    func shutdown() {
        stopAudioUnit()
    }

    private func registerWorkspaceNotifications() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screenAsleep = true
            self?.stopAudioUnit()
        }
        nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screenAsleep = false
            self?.scheduleUpdate(delay: 0.5)
        }
        nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.systemAsleep = true
            self?.stopAudioUnit()
        }
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.systemAsleep = false
            self?.screenAsleep = false
            self?.scheduleUpdate(delay: 1.0)
        }
    }

    private func registerAudioDeviceListener() {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        AudioObjectAddPropertyListener(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            AudioKeepAliveController.defaultDeviceChanged,
            selfPtr
        )
    }

    private func scheduleUpdate(delay: TimeInterval) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.pendingUpdateWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.evaluateState()
            }
            self.pendingUpdateWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func defaultOutputIsBuiltIn() -> Bool {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else {
            return false
        }

        var transportType: UInt32 = 0
        var tSize = UInt32(MemoryLayout<UInt32>.size)
        var tAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(deviceID, &tAddr, 0, nil, &tSize, &transportType) == noErr else {
            return false
        }

        var sr: Float64 = 48000.0
        var srSize = UInt32(MemoryLayout<Float64>.size)
        var srAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &srAddr, 0, nil, &srSize, &sr) == noErr, sr > 0 {
            sampleRate = sr
        }

        return transportType == kAudioDeviceTransportTypeBuiltIn
    }

    private func evaluateState() {
        if screenAsleep || systemAsleep {
            stopAudioUnit()
            return
        }
        if defaultOutputIsBuiltIn() {
            if !isRunning {
                startAudioUnit()
            }
        } else {
            stopAudioUnit()
        }
    }

    private func startAudioUnit() {
        stopAudioUnit()

        var desc = AudioComponentDescription(
            componentType: kAudioUnitType_Output,
            componentSubType: kAudioUnitSubType_DefaultOutput,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        )
        guard let comp = AudioComponentFindNext(nil, &desc) else { return }

        var unit: AudioComponentInstance?
        guard AudioComponentInstanceNew(comp, &unit) == noErr, let au = unit else { return }

        // Explicitly request 32-bit float non-interleaved matching device sample rate
        var streamFormat = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 2,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        AudioUnitSetProperty(
            au,
            kAudioUnitProperty_StreamFormat,
            kAudioUnitScope_Input,
            0,
            &streamFormat,
            UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        )

        var cb = AURenderCallbackStruct(
            inputProc: AudioKeepAliveController.renderCallback,
            inputProcRefCon: Unmanaged.passUnretained(self).toOpaque()
        )
        let statusSet = AudioUnitSetProperty(
            au,
            kAudioUnitProperty_SetRenderCallback,
            kAudioUnitScope_Input,
            0,
            &cb,
            UInt32(MemoryLayout<AURenderCallbackStruct>.size)
        )
        if statusSet != noErr {
            AudioComponentInstanceDispose(au)
            return
        }

        if AudioUnitInitialize(au) != noErr {
            AudioComponentInstanceDispose(au)
            return
        }

        if AudioOutputUnitStart(au) != noErr {
            AudioUnitUninitialize(au)
            AudioComponentInstanceDispose(au)
            return
        }

        audioUnit = au
        isRunning = true
    }

    private func stopAudioUnit() {
        guard let au = audioUnit else {
            isRunning = false
            return
        }
        AudioOutputUnitStop(au)
        AudioUnitUninitialize(au)
        AudioComponentInstanceDispose(au)
        audioUnit = nil
        isRunning = false
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let controller = AudioKeepAliveController()
controller.start()

signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let termSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termSource.setEventHandler {
    controller.shutdown()
    exit(0)
}
termSource.resume()

let intSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
intSource.setEventHandler {
    controller.shutdown()
    exit(0)
}
intSource.resume()

app.run()
