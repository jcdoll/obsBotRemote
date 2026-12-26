import ObsbotRemoteCore
import SwiftUI

/// Keep transmitter controls distinct from the Mac input, which affects every app.
struct CameraWirelessView: View {
  let status: OBSBOTAudioStatus
  let apply: (OBSBOTWirelessChange) -> Void
  @State private var expanded = false

  var body: some View {
    VStack(alignment: .leading, spacing: CameraControlsLayout.rowSpacing) {
      if status.bluetooth {
        Text("Wireless Microphone").font(.headline)
        Text("Bluetooth mode is selected. Wireless transmitter settings are unavailable.")
          .foregroundStyle(.secondary)
      } else if status.transmitters.isEmpty {
        Text("Wireless Microphone").font(.headline)
        Text("No wireless mic connected. Turn on your mic, then click Refresh.")
          .foregroundStyle(.secondary)
      } else {
        ForEach(status.transmitters, id: \.slot) { mic in
          transmitter(mic)
        }
        if let settings = status.wireless {
          if status.transmitters.count > 1 {
            Text("Shared Settings").font(.headline).padding(.top, 6)
            Text("Changes below apply to both wireless microphones.")
              .font(.callout).foregroundStyle(.secondary)
          }
          noiseControl
          DisclosureGroup("More Wireless Settings", isExpanded: $expanded) {
            receiver(settings)
              .padding(.top, CameraControlsLayout.rowSpacing)
          }
        } else {
          Text("Wireless settings unavailable. Click Refresh to try again.")
            .foregroundStyle(.secondary)
        }
      }
    }
  }

  @ViewBuilder private func transmitter(_ mic: OBSBOTTransmitter) -> some View {
    HStack {
      Text("Wireless Mic \(mic.number)").font(.headline)
      Spacer()
      if let battery = mic.battery {
        Text("Battery \(battery)%").monospacedDigit()
      } else {
        Text("Battery unavailable")
      }
      if let charging = mic.charging { chargingStatus(charging) }
    }
    if let gain = mic.gainDB, let muted = mic.muted {
      HStack(spacing: 24) {
        Stepper(
          value: binding(gain) { .gain(mic.slot, $0) },
          in: Int8.min...Int8.max
        ) {
          LabeledContent("Gain", value: "\(gain) dB").monospacedDigit()
        }
        .help("Adjust the transmitter gain in 1 dB steps")
        Toggle("Mute Mic \(mic.number)", isOn: binding(muted) { .mute(mic.slot, $0) })
      }
    }
    if let mode = mic.equalizer {
      Picker("Equalizer", selection: binding(mode) { .equalizer(mic.slot, $0) }) {
        Text("Off").tag(OBSBOTMicEQ.off)
        Text("Original").tag(OBSBOTMicEQ.original)
        Text("Full").tag(OBSBOTMicEQ.full)
        Text("Bright").tag(OBSBOTMicEQ.bright)
      }.pickerStyle(.segmented)
    } else if status.wireless != nil {
      Text("Equalizer unavailable").foregroundStyle(.secondary)
    }
  }

  @ViewBuilder private func chargingStatus(_ state: OBSBOTMicCharging) -> some View {
    switch state {
    case .off: Text("Not charging").foregroundStyle(.secondary)
    case .sleep: Text("Asleep")
    case .charging: Label("Charging", systemImage: "bolt.fill")
    case .complete: Text("Charged")
    case .overVoltage: Label("Overvoltage", systemImage: "exclamationmark.triangle")
    }
  }

  @ViewBuilder private var noiseControl: some View {
    if let level = status.transmitters.first?.noiseReduction,
      status.transmitters.allSatisfy({ $0.noiseReduction != nil })
    {
      let selection = status.transmitters.allSatisfy { $0.noiseReduction == level } ? level : nil
      Picker(
        "Noise reduction",
        selection: Binding(
          get: { selection },
          set: { value in
            if let value { apply(.noiseReduction(value)) }
          })
      ) {
        if selection == nil { Text("Mixed").tag(OBSBOTNoiseReduction?.none) }
        ForEach(OBSBOTNoiseReduction.allCases, id: \.self) { option in
          Text(String(describing: option).capitalized).tag(Optional(option))
        }
      }.pickerStyle(.segmented)
    } else {
      Text("Noise reduction unavailable").foregroundStyle(.secondary)
    }
  }

  private func receiver(_ settings: OBSBOTWirelessSettings) -> some View {
    VStack(alignment: .leading, spacing: CameraControlsLayout.rowSpacing) {
      if let mode = settings.sound {
        Picker("Sound mode", selection: binding(mode) { .sound($0) }) {
          Text("Mono").tag(OBSBOTMicSound.mono)
          Text("Stereo").tag(OBSBOTMicSound.stereo)
        }.pickerStyle(.segmented)
      } else {
        Text("Sound mode unavailable").foregroundStyle(.secondary)
      }
      Toggle("Reduce loud peaks", isOn: binding(settings.peakProtection) { .peakProtection($0) })
        .help("Use dynamic range compression on the wireless microphone")
      HStack(spacing: 22) {
        Toggle("Status LED", isOn: binding(settings.led) { .led($0) })
        Toggle("Vibration", isOn: binding(settings.vibration) { .vibration($0) })
      }
      Toggle("Enable function button", isOn: binding(settings.buttonEnabled) { .buttonEnabled($0) })
      if let action = settings.button {
        Picker("Button action", selection: binding(action) { .button($0) }) {
          Text("Track Person").tag(OBSBOTMicButton.track)
          Text("Switch Tracking Mode").tag(OBSBOTMicButton.switchTracking)
          Text("Zoom to 1x").tag(OBSBOTMicButton.zoomOne)
          Text("Auto Frame").tag(OBSBOTMicButton.autoFrame)
          Text("Record in OBSBOT Center").tag(OBSBOTMicButton.record)
        }.disabled(!settings.buttonEnabled)
        if settings.buttonEnabled && action == .record {
          Text("Recording requires OBSBOT Center. OBSBOT Remote does not record.")
            .font(.callout).foregroundStyle(.secondary)
        }
      } else {
        Text("Button action unavailable").foregroundStyle(.secondary)
      }
      if let source = settings.voiceSource {
        Picker("Voice control source", selection: binding(source) { .voiceSource($0) }) {
          ForEach(OBSBOTMicSlot.allCases, id: \.self) { slot in
            let online = status.slots.contains(slot)
            Text(online ? "Mic \(slot.rawValue)" : "Mic \(slot.rawValue) (offline)").tag(slot)
              .disabled(!online)
          }
        }.help("Choose which wireless microphone the camera listens to for voice commands")
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func binding<Value>(_ current: Value, _ change: @escaping (Value) -> OBSBOTWirelessChange)
    -> Binding<Value>
  {
    Binding(get: { current }, set: { apply(change($0)) })
  }
}
