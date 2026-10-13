// airpods-mic-guard: Verhindert, dass macOS das (defekte) AirPods-Mikrofon als Eingang nutzt.
// Sobald das Standard-Eingabegerät ein Bluetooth-Gerät mit "AirPods" im Namen ist,
// wird auf das eingebaute Mikrofon zurückgeschaltet.

import CoreAudio
import Foundation

let blockedNameFragment = ProcessInfo.processInfo.environment["BLOCKED_NAME"] ?? "AirPods"

func log(_ msg: String) {
    let ts = ISO8601DateFormatter().string(from: Date())
    print("[\(ts)] \(msg)")
    fflush(stdout)
}

func getProperty<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                    _ initial: T) -> T? {
    var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                          mElement: kAudioObjectPropertyElementMain)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    let status = AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value)
    return status == noErr ? value : nil
}

func deviceName(_ id: AudioDeviceID) -> String {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                          mScope: kAudioObjectPropertyScopeGlobal,
                                          mElement: kAudioObjectPropertyElementMain)
    var name: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr,
          let n = name?.takeRetainedValue() else { return "?" }
    return n as String
}

func transport(_ id: AudioDeviceID) -> UInt32 {
    getProperty(id, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0
}

func hasInput(_ id: AudioDeviceID) -> Bool {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                          mScope: kAudioObjectPropertyScopeInput,
                                          mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size > 0
}

func allDevices() -> [AudioDeviceID] {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                          mScope: kAudioObjectPropertyScopeGlobal,
                                          mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size)
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids)
    return ids
}

func defaultInput() -> AudioDeviceID? {
    getProperty(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice,
                kAudioObjectPropertyScopeGlobal, AudioDeviceID(0))
}

func isBlocked(_ id: AudioDeviceID) -> Bool {
    let t = transport(id)
    let bt = t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    return bt && deviceName(id).contains(blockedNameFragment)
}

func builtInMic() -> AudioDeviceID? {
    allDevices().first { transport($0) == kAudioDeviceTransportTypeBuiltIn && hasInput($0) }
}

// Zuletzt genutztes erlaubtes Eingabegerät; dorthin wird zurückgeschaltet.
var lastGoodInput: AudioDeviceID?

func enforce() {
    guard let current = defaultInput() else { return }
    guard isBlocked(current) else {
        if lastGoodInput != current {
            lastGoodInput = current
            log("Merke Eingang '\(deviceName(current))'")
        }
        return
    }
    let previous = lastGoodInput.flatMap { id in
        allDevices().contains(id) && hasInput(id) && !isBlocked(id) ? id : nil
    }
    guard var target = previous ?? builtInMic() else { log("Kein Ersatz-Mikrofon gefunden"); return }
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                          mScope: kAudioObjectPropertyScopeGlobal,
                                          mElement: kAudioObjectPropertyElementMain)
    let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
                                            UInt32(MemoryLayout<AudioDeviceID>.size), &target)
    log(status == noErr
        ? "Eingang '\(deviceName(current))' -> '\(deviceName(target))' umgestellt"
        : "Umschalten fehlgeschlagen (\(status))")
}

var watched = [
    AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                               mScope: kAudioObjectPropertyScopeGlobal,
                               mElement: kAudioObjectPropertyElementMain),
    AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                               mScope: kAudioObjectPropertyScopeGlobal,
                               mElement: kAudioObjectPropertyElementMain),
]
for i in watched.indices {
    AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &watched[i],
                                        DispatchQueue.main) { _, _ in enforce() }
}

log("airpods-mic-guard gestartet (blockiert: \(blockedNameFragment))")
enforce()
dispatchMain()
