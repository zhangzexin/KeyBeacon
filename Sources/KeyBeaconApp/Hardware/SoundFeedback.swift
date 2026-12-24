import AppKit
import KeyBeaconCore

@MainActor
enum SoundFeedback {
    static func play(_ sound: SwitchSound) {
        guard sound != .none else { return }
        if let nsSound = NSSound(named: NSSound.Name(sound.rawValue)) {
            nsSound.volume = 0.5
            nsSound.play()
        }
    }
}
