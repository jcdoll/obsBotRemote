import AppKit
import ObsbotRemoteCore

/// Reads the device timer on demand, independently of remote hotkey capture.
@MainActor
final class AutoSleepMenu: NSObject, NSMenuDelegate {
  let menu = NSMenu(title: "Auto Sleep")
  private let status = NSMenuItem()
  private let coordinator: CameraControlCoordinator
  private let log: (String) -> Void
  private var busy = false

  init(coordinator: CameraControlCoordinator, log: @escaping (String) -> Void) {
    self.coordinator = coordinator
    self.log = log
    super.init()
    menu.delegate = self
    menu.autoenablesItems = false
    status.isEnabled = false
    menu.addItem(status)
    for timer in OBSBOTAutoSleep.allCases {
      let item = menu.addItem(
        withTitle: timer.title, action: #selector(selectTimer(_:)), keyEquivalent: "")
      item.target = self
      item.tag = Int(timer.rawValue)
      item.isEnabled = false
    }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard !busy else { return }
    busy = true
    showStatus("Reading camera...")
    coordinator.enqueue(
      completion: { [weak self] result in
        guard let self else { return }
        self.busy = false
        switch result {
        case .success(let seconds):
          self.showTimer(seconds)
        case .failure(let message):
          self.showStatus("Camera unavailable")
          self.log("Could not read Auto Sleep: \(message)")
        }
      },
      operation: { coordinator in
        try coordinator.controller.readOBSBOTCameraSettings().autoSleepSeconds
      })
  }

  @objc private func selectTimer(_ sender: NSMenuItem) {
    guard !busy, sender.isEnabled, sender.state != .on,
      let timer = OBSBOTAutoSleep(rawValue: Int16(sender.tag))
    else { return }
    busy = true
    showStatus("Setting Auto Sleep...")
    coordinator.enqueue(
      completion: { [weak self] result in
        guard let self else { return }
        self.busy = false
        switch result {
        case .success:
          self.showTimer(timer.rawValue)
          self.log("Set Auto Sleep to \(timer.title).")
        case .failure(let message):
          self.showStatus("Setting unconfirmed")
          self.log("Could not confirm Auto Sleep: \(message)")
          let alert = NSAlert()
          alert.messageText = "Could not confirm Auto Sleep"
          alert.informativeText = "\(message)\n\nReopen Auto Sleep to check the camera setting."
          alert.runModal()
        }
      },
      operation: { coordinator in
        try coordinator.controller.setOBSBOTAutoSleep(timer)
      })
  }

  /// Clear the previous checkmark while the camera value is unknown.
  private func showStatus(_ message: String) {
    status.title = message
    status.isHidden = false
    for item in menu.items {
      item.isEnabled = false
      item.state = .off
    }
  }

  private func showTimer(_ seconds: Int16) {
    status.isHidden = OBSBOTAutoSleep(rawValue: seconds) != nil
    if !status.isHidden {
      status.title = seconds < 0 ? "Unknown timer" : "Current: \(seconds) seconds"
      status.state = seconds < 0 ? .off : .on
    }
    for item in menu.items where item !== status {
      item.isEnabled = true
      item.state = item.tag == Int(seconds) ? .on : .off
    }
  }
}

extension OBSBOTAutoSleep {
  fileprivate var title: String {
    switch self {
    case .never: "Never"
    case .oneHour: "1 hour"
    case .twoHours: "2 hours"
    default: "\(rawValue / 60) minutes"
    }
  }
}
