import CoreGraphics
import Foundation

// Posts a scripted key sequence and prints when each event went out (epoch ms), for evals that need keys
// kept down. Tokens: `<key>+` presses, `<key>-` releases, a number waits that many ms.
// Keys: cmd shift opt ctrl tab grave. Example: cmd+ tab+ 3000 tab- 1000 cmd-
let keyCodes: [String: CGKeyCode] = ["cmd": 55, "shift": 56, "opt": 58, "ctrl": 59, "tab": 48, "grave": 50]
let modifierFlags: [String: CGEventFlags] = ["cmd": .maskCommand, "shift": .maskShift, "opt": .maskAlternate, "ctrl": .maskControl]
let source = CGEventSource(stateID: .hidSystemState)
var flags = CGEventFlags()
setvbuf(stdout, nil, _IOLBF, 0)
guard CGPreflightPostEventAccess() else {
    fputs("post-key-script: this process may not post key events. Grant Accessibility to the app that runs it (e.g. the terminal).\n", stderr)
    exit(3)
}

func post(_ name: String, _ down: Bool) {
    guard let keyCode = keyCodes[name], let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else { return }
    if let flag = modifierFlags[name] { if down { flags.insert(flag) } else { flags.remove(flag) } }
    event.flags = flags
    event.post(tap: .cghidEventTap)
    print("\(Int(Date().timeIntervalSince1970 * 1000)) \(name)\(down ? "+" : "-")")
}

for token in CommandLine.arguments.dropFirst() {
    if let ms = UInt32(token) { usleep(ms * 1000); continue }
    post(String(token.dropLast()), token.hasSuffix("+"))
    usleep(20_000)
}
