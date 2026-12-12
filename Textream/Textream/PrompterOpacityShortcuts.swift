import AppKit
import Carbon.HIToolbox

enum PrompterOpacityShortcut: UInt32, CaseIterable {
    case decrease = 1
    case increase

    var keyCode: UInt32 {
        switch self {
        case .decrease: UInt32(kVK_DownArrow)
        case .increase: UInt32(kVK_UpArrow)
        }
    }

    var keyLabel: String {
        switch self {
        case .decrease: "⌃⌘↓"
        case .increase: "⌃⌘↑"
        }
    }

    var opacityChange: Double {
        switch self {
        case .decrease: -NotchSettings.prompterOpacityStep
        case .increase: NotchSettings.prompterOpacityStep
        }
    }

    static func matching(_ event: NSEvent) -> Self? {
        let modifiers = event.modifierFlags.intersection([.control, .command, .shift, .option])
        guard modifiers == [.control, .command] else { return nil }
        return allCases.first { $0.keyCode == UInt32(event.keyCode) }
    }
}

final class PrompterOpacityShortcuts {
    private static let signature: OSType = 0x54524F50 // TROP
    private var handler: EventHandlerRef?
    private var registrations: [EventHotKeyRef] = []
    private var action: ((PrompterOpacityShortcut) -> Void)?

    isolated deinit { stop() }

    func start(action: @escaping (PrompterOpacityShortcut) -> Void) {
        stop()
        self.action = action
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let context = Unmanaged.passUnretained(self).toOpaque()
        let result = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr else { return result }
            // The application event target handles keyboard events on the main thread.
            return MainActor.assumeIsolated {
                guard identifier.signature == PrompterOpacityShortcuts.signature,
                      let shortcut = PrompterOpacityShortcut(rawValue: identifier.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                let shortcuts = Unmanaged<PrompterOpacityShortcuts>.fromOpaque(context).takeUnretainedValue()
                shortcuts.action?(shortcut)
                return noErr
            }
        }, 1, &eventType, context, &handler)
        guard result == noErr else {
            stop()
            return
        }

        for shortcut in PrompterOpacityShortcut.allCases {
            var registration: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.signature, id: shortcut.rawValue)
            let result = RegisterEventHotKey(shortcut.keyCode, UInt32(controlKey | cmdKey),
                                             identifier, target, 0, &registration)
            guard result == noErr, let registration else {
                stop()
                return
            }
            registrations.append(registration)
        }
    }

    func stop() {
        for registration in registrations {
            UnregisterEventHotKey(registration)
        }
        registrations.removeAll()
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
        action = nil
    }
}
