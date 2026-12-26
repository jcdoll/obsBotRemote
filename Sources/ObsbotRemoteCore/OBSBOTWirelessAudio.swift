/// Tiny 3 uses two 2.4 GHz slots. The SDK addresses them separately for gain and mute.
public enum OBSBOTMicSlot: UInt8, Sendable, CaseIterable {
  case first = 1
  case second
  var route: UInt8 { 0x18 | (rawValue << 6) }
}

public enum OBSBOTMicCharging: UInt8, Sendable {
  case off, sleep, charging, complete, overVoltage
}

public enum OBSBOTMicEQ: UInt8, CaseIterable, Sendable {
  case off, original, full, bright
}

public enum OBSBOTMicButton: UInt8, CaseIterable, Sendable {
  case track, switchTracking, zoomOne, record, autoFrame
}

public enum OBSBOTMicSound: UInt8, CaseIterable, Sendable {
  case mono, stereo
}

/// Only expose settings backed by a complete DevTWSInfo reply for an online transmitter.
public struct OBSBOTWirelessSettings: Sendable {
  public let button: OBSBOTMicButton?
  public let buttonEnabled: Bool
  public let vibration: Bool
  public let led: Bool
  public let sound: OBSBOTMicSound?
  public let peakProtection: Bool
  public let voiceSource: OBSBOTMicSlot?

  init(bytes: [UInt8], voice: [UInt8]?) {
    button = OBSBOTMicButton(rawValue: bytes[0])
    let flags = bytes[1]
    buttonEnabled = flags & 1 != 0
    vibration = flags & 2 != 0
    led = flags & 4 != 0
    sound = OBSBOTMicSound(rawValue: (flags >> 3) & 3)
    peakProtection = flags & 128 != 0
    if let voice, voice.count >= 2, voice[0] == 0 {
      voiceSource = OBSBOTMicSlot(rawValue: voice[1])
    } else {
      voiceSource = nil
    }
  }
}

public struct OBSBOTTransmitter: Sendable {
  public let slot: OBSBOTMicSlot
  public var number: Int { Int(slot.rawValue) }
  public let battery: UInt8?
  public let charging: OBSBOTMicCharging?
  public let muted: Bool?
  public let gainDB: Int8?
  public let equalizer: OBSBOTMicEQ?
  public let noiseReduction: OBSBOTNoiseReduction?

  init(slot: OBSBOTMicSlot, bytes: [UInt8]?) {
    self.slot = slot
    let index = Int(slot.rawValue) - 1
    battery = bytes.flatMap { $0[7 + index] <= 100 ? $0[7 + index] : nil }
    charging = bytes.flatMap { OBSBOTMicCharging(rawValue: $0[9 + index]) }
    muted = bytes.map { $0[2] & (1 << index) != 0 }
    gainDB = bytes.map { Int8(bitPattern: $0[5 + index]) }
    equalizer = bytes.flatMap { OBSBOTMicEQ(rawValue: $0[11 + index]) }
    noiseReduction = bytes.flatMap { info in
      guard info[2] & (4 << index) != 0 else { return .off }
      let level = info[3 + index]
      return level == 0 ? nil : OBSBOTNoiseReduction(rawValue: level)
    }
  }
}

/// Shared receiver changes must target exactly the set of microphones shown in the UI.
public enum OBSBOTWirelessChange: Sendable {
  case gain(OBSBOTMicSlot, Int8)
  case mute(OBSBOTMicSlot, Bool)
  case equalizer(OBSBOTMicSlot, OBSBOTMicEQ)
  case noiseReduction(OBSBOTNoiseReduction)
  case button(OBSBOTMicButton)
  case buttonEnabled(Bool)
  case vibration(Bool)
  case led(Bool)
  case peakProtection(Bool)
  case sound(OBSBOTMicSound)
  case voiceSource(OBSBOTMicSlot)

  /// OBSBOT Center SDK 2.1.0.10 maps twsSetAudioGainR and twsSetAudioMuteR to set 0x13.
  /// Tiny 3 cameraSetTWSFuncR uses a function, an enable byte and a 16-bit level.
  func packet(sequence: UInt16) -> [UInt8] {
    func send(_ command: UInt16, _ bytes: [UInt8], slot: OBSBOTMicSlot? = nil) -> [UInt8] {
      OBSBOTRemoteProtocol.makeV3CommandPacket(
        flag: 0x25, route: slot?.route ?? 2,
        v3CommandSet: slot == nil ? 2 : 0x13, v3CommandID: command, payload: bytes,
        sequence: sequence)
    }
    func feature(_ function: UInt8, _ enabled: Bool, level: UInt8 = 0) -> [UInt8] {
      send(0x302, [function, enabled ? 1 : 0, level, 0])
    }
    switch self {
    case .gain(let slot, let gain):
      let payload = OBSBOTRemoteProtocol.makeUInt32Payload(UInt32(bitPattern: Int32(gain)))
      return send(0xB5, payload, slot: slot)
    case .mute(let slot, let muted): return send(0xB7, [muted ? 1 : 0], slot: slot)
    case .equalizer(let slot, let mode):
      return feature(slot == .first ? 7 : 8, mode != .off, level: mode.rawValue)
    case .noiseReduction(let level): return feature(3, level != .off, level: level.rawValue)
    case .button(let button): return send(0x301, [button.rawValue])
    case .buttonEnabled(let enabled): return feature(0, enabled)
    case .vibration(let enabled): return feature(1, enabled)
    case .led(let enabled): return feature(2, enabled)
    case .peakProtection(let enabled): return feature(6, enabled)
    case .sound(let mode): return send(0x303, [mode.rawValue])
    case .voiceSource(let slot):
      // Tiny 3 sends this command with a reply request, unlike the other setters.
      return OBSBOTRemoteProtocol.makeV3CommandPacket(
        flag: 0x21, route: 2, v3CommandSet: 2,
        v3CommandID: 0x260, payload: [0, slot.rawValue], sequence: sequence)
    }
  }

  /// Gain has no documented minimum or maximum. Allow one step from a fresh device value.
  func available(on state: OBSBOTAudioStatus) -> Bool {
    guard let settings = state.wireless else { return false }
    switch self {
    case .gain(let slot, let value):
      guard let current = state.mic(slot)?.gainDB else { return false }
      return abs(Int(current) - Int(value)) == 1
    case .mute(let slot, _): return state.mic(slot)?.muted != nil
    case .equalizer(let slot, _): return state.mic(slot)?.equalizer != nil
    case .noiseReduction: return state.transmitters.allSatisfy { $0.noiseReduction != nil }
    case .button: return settings.button != nil && settings.buttonEnabled
    case .sound: return settings.sound != nil
    case .voiceSource(let slot): return settings.voiceSource != nil && state.mic(slot) != nil
    case .buttonEnabled, .vibration, .led, .peakProtection: return true
    }
  }

  func confirmed(by state: OBSBOTAudioStatus) -> Bool {
    guard let settings = state.wireless else { return false }
    switch self {
    case .gain(let slot, let value): return state.mic(slot)?.gainDB == value
    case .mute(let slot, let value): return state.mic(slot)?.muted == value
    case .equalizer(let slot, let value): return state.mic(slot)?.equalizer == value
    case .noiseReduction(let level):
      return state.transmitters.allSatisfy { $0.noiseReduction == level }
    case .button(let value): return settings.button == value
    case .buttonEnabled(let value): return settings.buttonEnabled == value
    case .vibration(let value): return settings.vibration == value
    case .led(let value): return settings.led == value
    case .peakProtection(let value): return settings.peakProtection == value
    case .sound(let value): return settings.sound == value
    case .voiceSource(let value): return settings.voiceSource == value
    }
  }
}
