import Foundation
import WinSDK

import MooringsCore

// FitPage is what the fit dialog shows for an offer: the question, the sizes, one radio button per
// choice in the offer's order, and the radio Return picks.
struct FitPage: Equatable {
    // instruction is the dialog's main line, the question.
    var instruction: String
    // content says what does not fit, with the sizes.
    var content: String
    // choices lists the choices the radio buttons stand for, in their order.
    var choices: [FitChoice]
    // radios lists each choice's title.
    var radios: [String]
    // preferred is the index in radios selected when the dialog opens.
    var preferred: Int

    // init builds the page for offer, naming apps with name.
    init(_ offer: FitOffer, name: (String) -> String) {
        instruction = offer.question(name)
        content = offer.headline(name)
        choices = offer.choices
        radios = offer.choices.map { offer.title($0, name) }
        preferred = offer.preferred
    }
}

// FitDialog asks the owner what to do with an app that does not fit the slot it was anchored to,
// through a task dialog with a radio button per choice that works, the preferred one selected, and
// Anchor and Cancel, as the Mac's dialog asks.
enum FitDialog {
    // firstRadio is the id of the first radio button, one more for each after it.
    static let firstRadio = Int32(100)
    // anchor is the id of the Anchor button, IDOK so Return presses it.
    static let anchor = Int32(IDOK)
    // allowCancel is TDF_ALLOW_DIALOG_CANCELLATION, so Escape and the close box cancel.
    static let allowCancel = Int32(0x0008)
    // cancelButton is TDCBF_CANCEL_BUTTON.
    static let cancelButton = Int32(0x0008)
    // created is TDN_CREATED, sent once the dialog is shown.
    static let created = UINT(0)
    // clickButton is TDM_CLICK_BUTTON, WM_USER + 102, which presses the button whose id is wParam.
    static let clickButton = UINT(WM_USER + 102)
    // clickRadio is TDM_CLICK_RADIO_BUTTON, WM_USER + 110, which picks the radio whose id is wParam.
    static let clickRadio = UINT(WM_USER + 110)

    // Shown is how a dialog ended: the button pressed and the radio selected then.
    struct Shown {
        // button is the id of the button that closed the dialog, IDCANCEL on a cancel.
        var button: Int32
        // radio is the id of the radio button selected when it closed.
        var radio: Int32
    }

    // Driver holds the work a probe runs once the dialog is up.
    final class Driver {
        // drive runs with the dialog's window when it is shown.
        let drive: ((HWND) -> Void)?

        // init holds drive.
        init(_ drive: ((HWND) -> Void)?) {
            self.drive = drive
        }
    }

    // ask shows offer with the tray window as owner, naming apps with name, and returns the chosen
    // choice, or nil when the owner cancels or the dialog cannot be shown. Nothing has moved yet.
    static func ask(
        _ offer: FitOffer, name: (String) -> String, owner: HWND?, drive: ((HWND) -> Void)? = nil
    ) -> FitChoice? {
        let page = FitPage(offer, name: name)
        guard let shown = show(page, owner: owner, drive: drive), shown.button == anchor else { return nil }
        let i = Int(shown.radio - firstRadio)
        return page.choices.indices.contains(i) ? page.choices[i] : nil
    }

    // show runs page as a task dialog until the owner closes it and reports how it ended, or nil when
    // Windows refused to show it. drive, when given, runs with the dialog's window once it is up.
    static func show(_ page: FitPage, owner: HWND?, drive: ((HWND) -> Void)? = nil) -> Shown? {
        let text = WideStrings()
        defer { text.free() }
        let radios = page.radios.enumerated().map {
            TASKDIALOG_BUTTON(nButtonID: firstRadio + Int32($0.offset), pszButtonText: text.make($0.element))
        }
        let buttons = [TASKDIALOG_BUTTON(nButtonID: anchor, pszButtonText: text.make("Anchor"))]
        let driver = Driver(drive)
        let data = Unmanaged.passRetained(driver)
        defer { data.release() }
        var button = Int32(0)
        var radio = Int32(0)
        let result: HRESULT = radios.withUnsafeBufferPointer { radioList in
            buttons.withUnsafeBufferPointer { buttonList in
                var config = TASKDIALOGCONFIG()
                config.cbSize = UINT(MemoryLayout<TASKDIALOGCONFIG>.size)
                config.hwndParent = owner
                config.dwFlags = allowCancel
                config.dwCommonButtons = cancelButton
                config.pszWindowTitle = text.make("Moorings")
                config.pszMainInstruction = text.make(page.instruction)
                config.pszContent = text.make(page.content)
                config.cButtons = UINT(buttonList.count)
                config.pButtons = buttonList.baseAddress
                config.nDefaultButton = anchor
                config.cRadioButtons = UINT(radioList.count)
                config.pRadioButtons = radioList.baseAddress
                config.nDefaultRadioButton = firstRadio + Int32(page.preferred)
                config.pfCallback = { hwnd, note, _, _, data in
                    guard note == FitDialog.created, let hwnd, let bits = UnsafeRawPointer(bitPattern: Int(data))
                    else { return 0 }
                    Unmanaged<Driver>.fromOpaque(bits).takeUnretainedValue().drive?(hwnd)
                    return 0
                }
                config.lpCallbackData = LONG_PTR(Int(bitPattern: data.toOpaque()))
                return TaskDialogIndirect(&config, &button, &radio, nil)
            }
        }
        guard result >= 0 else {
            FileHandle.standardError.write(Data("fit: dialog not shown: \(result)\n".utf8))
            return nil
        }
        return Shown(button: button, radio: radio)
    }
}

// WideStrings hands out NUL-terminated UTF-16 copies that live until free, for structures that
// hold string pointers across a call.
final class WideStrings {
    // made lists every copy handed out.
    private var made: [UnsafeMutablePointer<WCHAR>] = []

    // make returns a copy of s that lives until free.
    func make(_ s: String) -> UnsafePointer<WCHAR> {
        let units = wide(s)
        let copy = UnsafeMutablePointer<WCHAR>.allocate(capacity: units.count)
        copy.initialize(from: units, count: units.count)
        made.append(copy)
        return UnsafePointer(copy)
    }

    // free releases every copy.
    func free() {
        for copy in made {
            copy.deallocate()
        }
        made = []
    }
}
