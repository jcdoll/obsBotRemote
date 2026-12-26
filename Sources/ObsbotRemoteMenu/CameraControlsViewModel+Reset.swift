import Foundation

extension CameraControlsViewModel {
  func resetCameraToFactoryDefaults() {
    invalidateReadback()
    setStatus(nil)
    aiModeNote = nil
    audio = nil

    runCommand(
      onSuccess: { [weak self] in
        Task { @MainActor in
          try? await Task.sleep(nanoseconds: 8_000_000_000)
          self?.loadInitialState()
        }
      },
      { completion in
        coordinator.resetCameraToFactoryDefaults(completion: completion)
      }
    )
  }
}
