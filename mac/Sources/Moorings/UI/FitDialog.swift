import AppKit
import MooringsCore

// FitDialog asks the owner what to do with an app that does not fit the slot it was anchored to,
// listing only the choices that work, each with its sizes, the preferred one selected.
@MainActor
enum FitDialog {
    // ask shows offer, naming apps with name, and calls done with the chosen choice, or nil when the
    // owner cancels. Nothing has moved until done runs.
    static func ask(_ offer: FitOffer, name: @escaping (String) -> String, done: @escaping (FitChoice?) -> Void) {
        let alert = NSAlert()
        alert.messageText = offer.question(name)
        alert.informativeText = offer.headline(name)
        alert.addButton(withTitle: "Anchor")
        alert.addButton(withTitle: "Cancel")
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        var radios: [NSButton] = []
        for (i, choice) in offer.choices.enumerated() {
            let radio = NSButton(radioButtonWithTitle: offer.title(choice, name), target: nil, action: nil)
            radio.state = i == offer.preferred ? .on : .off
            radio.target = RadioGroup.shared
            radio.action = #selector(RadioGroup.picked(_:))
            radios.append(radio)
            stack.addArrangedSubview(radio)
        }
        RadioGroup.shared.radios = radios
        let width = max(460, radios.map(\.fittingSize.width).max() ?? 0)
        stack.frame = NSRect(x: 0, y: 0, width: width, height: Double(radios.count) * 24)
        alert.accessoryView = stack
        NSApp.activate()
        let answer = alert.runModal()
        let picked = radios.firstIndex { $0.state == .on }
        RadioGroup.shared.radios = []
        done(answer == .alertFirstButtonReturn ? picked.map { offer.choices[$0] } : nil)
    }
}

// RadioGroup keeps one radio button of the dialog on at a time.
@MainActor
final class RadioGroup: NSObject {
    // shared is the group the open dialog uses.
    static let shared = RadioGroup()
    // radios lists the open dialog's radio buttons.
    var radios: [NSButton] = []

    // picked turns every radio but sender off.
    @objc func picked(_ sender: NSButton) {
        for radio in radios {
            radio.state = radio === sender ? .on : .off
        }
    }
}
