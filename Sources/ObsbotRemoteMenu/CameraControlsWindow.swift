import SwiftUI

struct CameraControlsWindowView: View {
  enum Page: String {
    case camera = "Camera"
    case image = "Image"
    case audio = "Audio"
  }
  static let size = NSSize(width: 520, height: 546)
  @StateObject private var viewModel: CameraControlsViewModel
  @State private var page = Page.camera
  @State private var showingResetConfirmation = false

  init(runner: RemoteControlRunner, coordinator: CameraControlCoordinator) {
    _viewModel = StateObject(
      wrappedValue: CameraControlsViewModel(coordinator: coordinator) { [weak runner] message in
        runner?.appendCameraControlLog(message)
      }
    )
  }

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 12) {
        Label(viewModel.statusTitle, systemImage: "video")
          .font(.headline)
        Spacer()
        Button(action: refresh) {
          Label("Refresh", systemImage: "arrow.clockwise")
        }
        Button(action: viewModel.togglePower) {
          Label(viewModel.powerButtonTitle, systemImage: viewModel.powerButtonSystemImage)
        }
        .disabled(!viewModel.canTogglePower)
      }
      TabView(selection: $page) {
        camera
          .tabItem { Text(Page.camera.rawValue) }.tag(Page.camera)
        image
          .tabItem { Text(Page.image.rawValue) }.tag(Page.image)
        CameraAudioView(model: viewModel)
          .padding(18)
          .tabItem { Text(Page.audio.rawValue) }.tag(Page.audio)
      }
    }
    .padding(16)
    .frame(minWidth: Self.size.width, minHeight: Self.size.height)
    .onAppear { viewModel.loadInitialState() }
    .task(id: page) {
      if page == .audio { viewModel.refreshAudio() }
    }
    .alert("Restore factory settings?", isPresented: $showingResetConfirmation) {
      Button("Factory Reset", role: .destructive) {
        viewModel.resetCameraToFactoryDefaults()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This restores all camera settings, recenters the gimbal, and reboots the camera.")
    }
  }

  private func refresh() {
    viewModel.loadInitialState()
    if page == .audio { viewModel.refreshAudio() }
  }

  private var camera: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 24) {
        VStack(spacing: 8) {
          Text("Gimbal").font(.headline)
          VStack(spacing: 6) {
            iconButton("arrow.up", help: "Tilt up") { viewModel.move(.up) }
            HStack(spacing: 6) {
              iconButton("arrow.left", help: "Pan left") { viewModel.move(.left) }
              iconButton("scope", help: "Center gimbal", repeats: false) { viewModel.center() }
              iconButton("arrow.right", help: "Pan right") { viewModel.move(.right) }
            }
            iconButton("arrow.down", help: "Tilt down") { viewModel.move(.down) }
          }
          HStack {
            Text(viewModel.panText)
            Text(viewModel.tiltText)
          }
          .font(.callout).monospacedDigit().foregroundStyle(.secondary)
        }
        .disabled(viewModel.runStatus != .run)
        Divider().frame(height: 140)
        VStack(alignment: .leading, spacing: 10) {
          Text("Step Size").font(.headline)
          Stepper(value: $viewModel.panTiltStep, in: 3_600...72_000, step: 3_600) {
            LabeledContent("Pan and tilt", value: "\(viewModel.panTiltStep / 3600)\u{00B0}")
          }
          Stepper(value: $viewModel.zoomStep, in: 1...25) {
            LabeledContent("Zoom", value: "\(viewModel.zoomStep)")
          }
          Text("Applies to the buttons here and on your remote.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.monospacedDigit()
      }
      Divider()
      HStack {
        Text("Zoom").font(.headline)
        iconButton("minus", help: "Zoom out") { viewModel.zoomOut() }
        Slider(
          value: Binding(get: { viewModel.zoomValue }, set: { viewModel.setDisplayedZoom($0) }),
          in: viewModel.zoomRange, onEditingChanged: { if !$0 { viewModel.setZoomFromSlider() } }
        )
        .accessibilityLabel("Zoom")
        iconButton("plus", help: "Zoom in") { viewModel.zoomIn() }
        Text("\(Int(viewModel.zoomValue.rounded()))").monospacedDigit()
          .frame(minWidth: 32, alignment: .trailing)
      }
      .disabled(viewModel.runStatus != .run)
      Divider()
      VStack(alignment: .leading, spacing: 9) {
        HStack {
          Text("AI Mode").font(.headline)
          if let note = viewModel.aiModeNote { Text(note).foregroundStyle(.secondary) }
        }
        Picker(
          "AI Mode",
          selection: Binding(get: { viewModel.aiModeChoice }, set: { viewModel.setAIMode($0) })
        ) {
          ForEach(CameraAIModeChoice.allCases) { choice in Text(choice.title).tag(choice) }
        }.pickerStyle(.segmented).labelsHidden()
          .help("Track a person, frame the upper body or face, follow a hand, or show the desk")
        Toggle(
          "Hand Gestures",
          isOn: Binding(
            get: { viewModel.handGesturesEnabled }, set: { viewModel.setHandGestureControls($0) })
        )
        .disabled(viewModel.handGestureControlsApplying)
        Text("Use hand gestures for tracking and zoom. Turning this off also stops AI tracking.")
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      .disabled(viewModel.runStatus != .run)
      Spacer(minLength: 0)
      Divider()
      HStack {
        Spacer()
        Button("Factory Reset\u{2026}", role: .destructive) { showingResetConfirmation = true }
          .help("Restore all camera settings and reboot")
          .disabled(viewModel.runStatus != .run)
      }
    }
    .padding(18)
  }

  private var image: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Lens and Exposure").font(.headline)
      Picker(
        "Field of View",
        selection: Binding(
          get: { viewModel.fieldOfViewChoice },
          set: { viewModel.setFieldOfView($0) })
      ) {
        ForEach(CameraFieldOfViewChoice.allCases) { choice in
          Text(choice.title).tag(choice)
        }
      }
      .pickerStyle(.segmented)
      Toggle(
        "HDR",
        isOn: Binding(get: { viewModel.hdrEnabled }, set: { viewModel.setHDR($0) })
      )
      Toggle(
        "Face-based Auto Exposure",
        isOn: Binding(
          get: { viewModel.faceAutoExposureEnabled },
          set: { viewModel.setFaceAutoExposure($0) })
      )
      Toggle(
        "Face-based Auto Focus",
        isOn: Binding(
          get: { viewModel.faceAutoFocusEnabled },
          set: { viewModel.setFaceAutoFocus($0) })
      )
      Divider()
      Text("Picture").font(.headline)
      imageSlider(
        title: "Brightness",
        value: Binding(
          get: { viewModel.brightnessValue },
          set: { viewModel.setDisplayedBrightness($0) }),
        range: viewModel.brightnessRange,
        available: viewModel.brightnessAvailable,
        commit: viewModel.setBrightnessFromSlider
      )
      imageSlider(
        title: "Contrast",
        value: Binding(
          get: { viewModel.contrastValue },
          set: { viewModel.setDisplayedContrast($0) }),
        range: viewModel.contrastRange,
        available: viewModel.contrastAvailable,
        commit: viewModel.setContrastFromSlider
      )
      imageSlider(
        title: "Saturation",
        value: Binding(
          get: { viewModel.saturationValue },
          set: { viewModel.setDisplayedSaturation($0) }),
        range: viewModel.saturationRange,
        available: viewModel.saturationAvailable,
        commit: viewModel.setSaturationFromSlider
      )
      Divider()
      Toggle(
        "Auto White Balance",
        isOn: Binding(
          get: { viewModel.whiteBalanceAuto },
          set: { viewModel.setWhiteBalanceAuto($0) })
      )
      .disabled(!viewModel.whiteBalanceAutoAvailable)
      imageSlider(
        title: "Temperature",
        value: Binding(
          get: { viewModel.whiteBalanceValue },
          set: { viewModel.setDisplayedWhiteBalance($0) }),
        range: viewModel.whiteBalanceRange,
        available: viewModel.whiteBalanceAvailable && !viewModel.whiteBalanceAuto,
        unit: " K",
        commit: viewModel.setWhiteBalanceFromSlider
      )
      Spacer(minLength: 0)
      Divider()
      HStack {
        Spacer()
        Button("Reset Image", action: viewModel.resetImageControls)
          .help("Reset brightness, contrast, saturation and white balance")
      }
    }
    .disabled(viewModel.runStatus != .run)
    .padding(18)
  }

  private func iconButton(
    _ symbol: String, help: String, repeats: Bool = true,
    action: @escaping @MainActor @Sendable () -> Void
  ) -> some View {
    RepeatButton(action: action, repeatAction: repeats ? action : nil) {
      Image(systemName: symbol).frame(width: 28, height: 18)
    }
    .accessibilityLabel(help)
    .help(help)
  }

  private func imageSlider(
    title: String,
    value: Binding<Double>,
    range: ClosedRange<Double>,
    available: Bool,
    unit: String = "",
    commit: @escaping () -> Void
  ) -> some View {
    HStack(spacing: 10) {
      Text(title)
        .frame(width: 94, alignment: .leading)
      Slider(
        value: value,
        in: range,
        onEditingChanged: { editing in
          if !editing {
            commit()
          }
        }
      )
      .accessibilityLabel(title)
      .disabled(!available)
      Text(available ? "\(Int(value.wrappedValue.rounded()))\(unit)" : "\u{2014}")
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .frame(width: 62, alignment: .trailing)
    }
  }

}
