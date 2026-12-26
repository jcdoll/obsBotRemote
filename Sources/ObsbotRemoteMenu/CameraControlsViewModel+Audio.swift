import ObsbotRemoteCore

struct CameraAudio: Sendable {
  let status: OBSBOTAudioStatus?
  let input: CameraAudioInput?
  let error: String?
}

extension CameraControlsViewModel {
  /// Audio remains readable if the camera's pan, tilt or zoom query failed.
  func refreshAudio(change: OBSBOTAudioChange? = nil, input: CameraAudioInput.Change? = nil) {
    guard !audioBusy else { return }
    let device = audio?.input
    audioBusy = true
    audioError = nil
    coordinator.enqueue { [weak self] (result: CameraControlCommandResult<CameraAudio>) in
      guard let self else { return }
      self.audioBusy = false
      switch result {
      case .success(let snapshot):
        self.audio = snapshot
        self.audioError = snapshot.error
      case .failure(let message):
        self.audio = nil
        self.audioError = message
      }
      if let error = self.audioError { self.log(error) }
    } operation: { coordinator in
      let controller = coordinator.controller
      var message: String?
      if let input, device?.apply(input) != true {
        message = "Could not confirm the macOS input change. Check Sound settings."
      }
      let status: OBSBOTAudioStatus?
      if let change {
        do { status = try controller.applyOBSBOTAudio(change) } catch {
          message = "Could not confirm the microphone change. Refresh to check."
          status = try? controller.readOBSBOTAudio()
        }
      } else {
        status = try? controller.readOBSBOTAudio()
      }
      return CameraAudio(status: status, input: CameraAudioInput.current(), error: message)
    }
  }
}
