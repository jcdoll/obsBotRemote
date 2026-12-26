import CoreAudio
import Foundation

/// Controls the Tiny 3's macOS input across apps without opening an audio stream.
struct CameraAudioInput: Sendable {
  enum Change: Sendable {
    case volume(Float)
    case mute(Bool)
  }

  let device: AudioDeviceID
  let volume: Float?
  let muted: Bool?

  /// Fail closed when there is no unique matching USB input. Never use the default device.
  static func current() -> Self? {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices,
      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    let system = AudioObjectID(kAudioObjectSystemObject)
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else {
      return nil
    }
    var devices = [AudioDeviceID](
      repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else {
      return nil
    }
    let matches = devices.filter(isCamera)
    guard matches.count == 1, let device = matches.first else { return nil }
    let level = read(device, kAudioDevicePropertyVolumeScalar).map(Float.init(bitPattern:))
    let mute = read(device, kAudioDevicePropertyMute)
    return Self(
      device: device, volume: level.flatMap { (0...1).contains($0) ? $0 : nil },
      muted: mute.map { $0 != 0 })
  }

  private static func isCamera(_ id: AudioDeviceID) -> Bool {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyTransportType,
      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<UInt32>.size)
    var transport: UInt32 = 0
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr,
      transport == kAudioDeviceTransportTypeUSB
    else { return false }
    address.mSelector = kAudioObjectPropertyName
    var name: Unmanaged<CFString>?
    size = UInt32(MemoryLayout.size(ofValue: name))
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr,
      let name = name?.takeRetainedValue()
    else { return false }
    return name as String == "OBSBOT Tiny 3 Microphone"
  }

  private static func input(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeInput,
      mElement: kAudioObjectPropertyElementMain)
  }

  private static func read(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32?
  {
    var address = input(selector)
    var writable: DarwinBoolean = false
    var size = UInt32(MemoryLayout<UInt32>.size)
    var value: UInt32 = 0
    guard AudioObjectIsPropertySettable(id, &address, &writable) == noErr, writable.boolValue,
      AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr
    else { return nil }
    return value
  }

  /// Recheck device identity and wait for asynchronous Core Audio property changes.
  func apply(_ change: Change) -> Bool {
    guard let current = Self.current(), current.device == device else { return false }
    var address: AudioObjectPropertyAddress
    var value: UInt32
    switch change {
    case .volume(let level):
      guard current.volume != nil, (0...1).contains(level) else { return false }
      address = Self.input(kAudioDevicePropertyVolumeScalar)
      value = level.bitPattern
    case .mute(let muted):
      guard current.muted != nil else { return false }
      address = Self.input(kAudioDevicePropertyMute)
      value = muted ? 1 : 0
    }
    guard
      AudioObjectSetPropertyData(
        device, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: value)), &value) == noErr
    else { return false }
    for _ in 0..<5 {
      Thread.sleep(forTimeInterval: 0.04)
      guard let updated = Self.current(), updated.device == device else { return false }
      switch change {
      case .volume(let level):
        if let actual = updated.volume, abs(actual - level) < 0.02 { return true }
      case .mute(let muted):
        if updated.muted == muted { return true }
      }
    }
    return false
  }
}
