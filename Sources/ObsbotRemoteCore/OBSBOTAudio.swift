import Foundation

/// Tiny 3 built-in pickup patterns, from SDK AudioModeType.
public enum OBSBOTPickupMode: UInt8, Sendable, CaseIterable {
  case smartOmni = 0
  case spatial = 1
  case directional = 2
  case bidirectional = 4
  case pure = 5
}

public enum OBSBOTNoiseReduction: UInt8, Sendable, CaseIterable {
  case off, low, medium, high
}

public struct OBSBOTTransmitter: Sendable {
  public let number: Int
  public let battery: UInt8?
  public let muted: Bool?
  public let noiseReduction: OBSBOTNoiseReduction?
}

/// The status mask determines presence. DevTWSInfo can retain settings after disconnect.
public struct OBSBOTAudioStatus: Sendable {
  public enum Source: UInt8, Sendable {
    case builtIn, line, external, wireless, usb
  }

  public let source: Source?
  public let pickup: OBSBOTPickupMode?
  public let bluetooth: Bool
  public let automatic: Bool?
  public let transmitters: [OBSBOTTransmitter]

  /// Decode SDK CameraStatus.tiny and optional AudioSelectAttr and DevTWSInfo replies.
  public init(status: [UInt8], selection: [UInt8]?, wireless: [UInt8]?) throws {
    guard status.count >= 42, status[0] >= 42 else {
      throw UVCRequestError.invalidResponse(
        operation: "Tiny 3 audio", reason: "missing audio status")
    }
    source = Source(rawValue: status[40] & 7)
    pickup = OBSBOTPickupMode(rawValue: status[40] >> 3)
    bluetooth = status[41] & 1 != 0
    if let selection, selection.count == 3, selection[0] == 1, selection[1] <= 1 {
      automatic = selection[1] == 1
    } else {
      automatic = nil
    }
    let mask = bluetooth ? 0 : (status[41] >> 1) & 3
    transmitters = (0...1).compactMap { index in
      guard mask & (1 << index) != 0 else { return nil }
      guard let wireless, wireless.count == 16 else {
        return OBSBOTTransmitter(number: index + 1, battery: nil, muted: nil, noiseReduction: nil)
      }
      let enabled = wireless[2] & (4 << index) != 0
      let battery = wireless[7 + index]
      let level = wireless[3 + index]
      return OBSBOTTransmitter(
        number: index + 1,
        battery: battery <= 100 ? battery : nil, muted: wireless[2] & (1 << index) != 0,
        noiseReduction: enabled ? (level == 0 ? nil : OBSBOTNoiseReduction(rawValue: level)) : .off)
    }
  }
}

public enum OBSBOTAudioChange: Sendable {
  case pickup(OBSBOTPickupMode)
  case automatic(Bool)
  case noiseReduction(OBSBOTNoiseReduction, microphones: [Int])

  /// SDK 2.1.0.10 cameraSetAudioModeU, cameraSetAudioSelect and cameraSetTWSFuncR.
  public func packet(sequence: UInt16) -> [UInt8] {
    switch self {
    case .pickup(let mode):
      var bytes = [UInt8](repeating: 0, count: OBSBOTRemoteProtocol.uvcPacketLength)
      bytes[0...3] = [0x22, 2, 0, mode.rawValue]
      return bytes
    case .automatic(let enabled):
      return OBSBOTRemoteProtocol.makeV3CommandPacket(
        flag: 0x21, route: 2, v3CommandSet: 2,
        v3CommandID: 0x22B, payload: [enabled ? 1 : 0], sequence: sequence)
    case .noiseReduction(let level, _):
      return OBSBOTRemoteProtocol.makeV3CommandPacket(
        flag: 0x21, route: 2, v3CommandSet: 2,
        v3CommandID: 0x302, payload: [3, level == .off ? 0 : 1, level.rawValue, 0],
        sequence: sequence)
    }
  }

  /// Do not change a different source if a transmitter disconnected during editing.
  public func available(on state: OBSBOTAudioStatus) -> Bool {
    switch self {
    case .pickup: state.source == .builtIn && state.pickup != nil
    case .automatic: state.automatic != nil
    case .noiseReduction(_, let microphones):
      !microphones.isEmpty && microphones == state.transmitters.map(\.number)
        && state.transmitters.allSatisfy { $0.noiseReduction != nil }
    }
  }

  func confirmed(by state: OBSBOTAudioStatus) -> Bool {
    guard available(on: state) else { return false }
    switch self {
    case .pickup(let mode): return state.pickup == mode
    case .automatic(let enabled): return state.automatic == enabled
    case .noiseReduction(let level, _):
      return state.transmitters.allSatisfy { $0.noiseReduction == level }
    }
  }
}

extension UVCController {
  /// Read only active transmitter details. A missing optional reply leaves that control unavailable.
  public func readOBSBOTAudio() throws -> OBSBOTAudioStatus {
    let bytes = try readExtensionUnitCurrent(
      unitID: OBSBOTRemoteProtocol.extensionUnitID,
      selector: OBSBOTRemoteProtocol.statusSelector, length: OBSBOTRemoteProtocol.uvcPacketLength)
    let status = try OBSBOTAudioStatus(status: bytes, selection: nil, wireless: nil)
    return try OBSBOTAudioStatus(
      status: bytes, selection: try? readAudioParameter(0x22A),
      wireless: status.transmitters.isEmpty ? nil : try? readAudioParameter(0x300))
  }

  /// Require both a current compatible source and a positive readback.
  public func applyOBSBOTAudio(_ change: OBSBOTAudioChange) throws -> OBSBOTAudioStatus {
    guard change.available(on: try readOBSBOTAudio()) else {
      throw UVCRequestError.invalidResponse(
        operation: "Microphone", reason: "setting no longer available")
    }
    let selector: UInt8
    if case .pickup = change {
      selector = OBSBOTRemoteProtocol.statusSelector
    } else {
      selector = OBSBOTRemoteProtocol.commandSelector
    }
    try setExtensionUnitCurrent(
      unitID: OBSBOTRemoteProtocol.extensionUnitID, selector: selector,
      payload: change.packet(sequence: .random(in: 1...UInt16.max)))
    for _ in 0..<3 {
      Thread.sleep(forTimeInterval: 0.08)
      let state = try readOBSBOTAudio()
      if change.confirmed(by: state) { return state }
    }
    throw UVCRequestError.invalidResponse(
      operation: "Microphone", reason: "camera did not confirm the change")
  }

  private func readAudioParameter(_ command: UInt16) throws -> [UInt8] {
    let sequence = UInt16.random(in: 1...UInt16.max)
    let packet = OBSBOTRemoteProtocol.makeV3CommandPacket(
      flag: 1, route: 2, v3CommandSet: 2,
      v3CommandID: command, payload: [], sequence: sequence)
    try setExtensionUnitCurrent(
      unitID: OBSBOTRemoteProtocol.extensionUnitID,
      selector: OBSBOTRemoteProtocol.commandSelector, payload: packet)
    for _ in 0..<6 {
      Thread.sleep(forTimeInterval: 0.02)
      let bytes = try readExtensionUnitCurrentAllowingShortRead(
        unitID: OBSBOTRemoteProtocol.extensionUnitID,
        selector: OBSBOTRemoteProtocol.commandSelector, length: OBSBOTRemoteProtocol.uvcPacketLength
      )
      if let payload = try? OBSBOTRemoteProtocol.rmResponsePayload(
        from: bytes, matchingSequence: sequence,
        commandSet: 2, commandID: command, operation: "Microphone")
      {
        return payload
      }
    }
    throw UVCRequestError.invalidResponse(operation: "Microphone", reason: "no matching response")
  }
}
