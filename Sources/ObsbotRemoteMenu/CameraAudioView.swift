import ObsbotRemoteCore
import SwiftUI

struct CameraAudioView: View {
  @ObservedObject var model: CameraControlsViewModel
  @State private var editingVolume: Float?

  var body: some View {
    VStack(alignment: .leading, spacing: CameraControlsLayout.sectionSpacing) {
      if let audio = model.audio {
        if let status = audio.status {
          VStack(alignment: .leading, spacing: CameraControlsLayout.rowSpacing) {
            Text("Microphone").font(.headline)
            LabeledContent("Active source", value: sourceName(status))
            if let automatic = status.automatic {
              Toggle(
                "Switch microphones automatically",
                isOn: Binding(
                  get: { automatic },
                  set: {
                    model.refreshAudio(change: .automatic($0))
                  }))
            } else {
              Text("Automatic switching unavailable").foregroundStyle(.secondary)
            }
            if status.source == .builtIn {
              if let pickup = status.pickup {
                Picker(
                  "Built-in pickup mode",
                  selection: Binding(
                    get: { pickup }, set: { model.refreshAudio(change: .pickup($0)) })
                ) {
                  ForEach(OBSBOTPickupMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                  }
                }
              } else {
                Text("Pickup mode unavailable").foregroundStyle(.secondary)
              }
            }
          }
          VStack(alignment: .leading, spacing: CameraControlsLayout.rowSpacing) {
            wireless(status)
          }
        } else {
          Text("Camera audio settings unavailable. Check the connection and refresh.")
            .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: CameraControlsLayout.rowSpacing) {
          Text("Mac Input").font(.headline)
          if let input = audio.input {
            macInput(input)
          } else {
            Text("Connect a single Tiny 3 microphone to adjust the Mac input.").foregroundStyle(
              .secondary)
          }
        }
      } else if model.audioBusy {
        ProgressView("Reading microphone settings\u{2026}").controlSize(.small)
      }
      if let error = model.audioError {
        Label(error, systemImage: "exclamationmark.triangle").font(.callout)
      }
      Spacer(minLength: 0)
    }.frame(maxWidth: .infinity, alignment: .leading).disabled(model.audioBusy)
  }

  private func sourceName(_ status: OBSBOTAudioStatus) -> String {
    switch status.source {
    case .builtIn: "Built-in microphone"
    case .wireless: status.bluetooth ? "Bluetooth" : "Wireless microphone"
    case .external: "External microphone"
    case .line: "Line input"
    case .usb: "USB microphone"
    case nil: "Unknown"
    }
  }

  @ViewBuilder private func wireless(_ status: OBSBOTAudioStatus) -> some View {
    Text("Wireless Microphone").font(.headline)
    if status.bluetooth {
      Text("Bluetooth mode is selected. Wireless transmitter settings are unavailable.")
        .foregroundStyle(.secondary)
    } else if status.transmitters.isEmpty {
      Text("No wireless mic connected. Turn on your mic, then click Refresh.")
        .foregroundStyle(.secondary)
    } else {
      ForEach(status.transmitters, id: \.number) { mic in
        HStack {
          Label("Mic \(mic.number) connected", systemImage: "mic")
          Spacer()
          if let muted = mic.muted { Text(muted ? "Muted" : "Unmuted") }
          if let battery = mic.battery {
            Text("Battery \(battery)%")
          } else {
            Text("Battery unavailable")
          }
        }.font(.callout)
      }
      if let level = status.transmitters.first?.noiseReduction,
        status.transmitters.allSatisfy({ $0.noiseReduction != nil })
      {
        let selection = status.transmitters.allSatisfy { $0.noiseReduction == level } ? level : nil
        Picker(
          status.transmitters.count == 2 ? "Noise reduction (both mics)" : "Noise reduction",
          selection: Binding(
            get: { selection },
            set: {
              if let newLevel = $0 {
                model.refreshAudio(
                  change: .noiseReduction(newLevel, microphones: status.transmitters.map(\.number)))
              }
            })
        ) {
          if selection == nil { Text("Mixed").tag(OBSBOTNoiseReduction?.none) }
          ForEach(OBSBOTNoiseReduction.allCases, id: \.self) { option in
            Text(String(describing: option).capitalized).tag(Optional(option))
          }
        }.help("Applies to all connected wireless microphones")
      } else {
        Text("Noise reduction unavailable").foregroundStyle(.secondary)
      }
    }
  }

  @ViewBuilder private func macInput(_ input: CameraAudioInput) -> some View {
    if let volume = input.volume {
      HStack {
        Slider(
          value: Binding(get: { editingVolume ?? volume }, set: { editingVolume = $0 }),
          in: 0...1,
          onEditingChanged: { editing in
            if !editing, let level = editingVolume {
              editingVolume = nil
              model.refreshAudio(input: .volume(level))
            }
          }
        ) { Text("Input volume") }
        Text((editingVolume ?? volume).formatted(.percent.precision(.fractionLength(0))))
          .monospacedDigit().frame(width: 44, alignment: .trailing)
      }
    } else {
      Text("Input volume unavailable").foregroundStyle(.secondary)
    }
    if let muted = input.muted {
      Toggle(
        "Mute microphone",
        isOn: Binding(get: { muted }, set: { model.refreshAudio(input: .mute($0)) }))
    } else {
      Text("Mute unavailable").foregroundStyle(.secondary)
    }
    Text("Applies to every app using the Tiny 3 microphone.").font(.callout).foregroundStyle(
      .secondary)
  }
}

extension OBSBOTPickupMode {
  fileprivate var title: String {
    switch self {
    case .smartOmni: "Smart Omni"
    case .spatial: "Spatial"
    case .directional: "Directional"
    case .bidirectional: "Dual-Directional"
    case .pure: "Pure"
    }
  }
}
