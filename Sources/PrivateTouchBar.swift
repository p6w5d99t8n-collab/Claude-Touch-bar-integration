import Cocoa

// Apples inoffizielle Touch-Bar-Schnittstelle, dieselbe wie bei MTMR und Pock.
// Übernommen aus lamddassds/claude-code-touchbar (MIT). Fehlt eine Funktion, passiert einfach nichts.

enum PrivateTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)

    private static func method(_ cls: AnyClass, _ name: String) -> (IMP, Selector)? {
        let sel = NSSelectorFromString(name)
        return class_getClassMethod(cls, sel).map { (method_getImplementation($0), sel) }
    }

    static var available: Bool {
        dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") != nil
            && method(NSTouchBarItem.self, "addSystemTrayItem:") != nil
            && method(NSTouchBar.self, "presentSystemModalTouchBar:placement:systemTrayItemIdentifier:") != nil
    }

    static func setPresence(_ id: NSTouchBarItem.Identifier, _ on: Bool) {
        guard let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: (@convention(c) (CFString, Bool) -> Void).self)(id.rawValue as CFString, on)
    }

    static func showCloseBox(_ on: Bool) {
        guard let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(sym, to: (@convention(c) (Bool) -> Void).self)(on)
    }

    static func addTrayItem(_ item: NSTouchBarItem) { tray("addSystemTrayItem:", item) }
    static func removeTrayItem(_ item: NSTouchBarItem) { tray("removeSystemTrayItem:", item) }

    private static func tray(_ name: String, _ item: NSTouchBarItem) {
        guard let (imp, sel) = method(NSTouchBarItem.self, name) else { return }
        unsafeBitCast(imp, to: (@convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void).self)(NSTouchBarItem.self, sel, item)
    }

    /// `wide`: über die ganze Touch Bar. Sonst neben Helligkeit und Lautstärke.
    static func present(_ bar: NSTouchBar, wide: Bool, tray: NSTouchBarItem.Identifier) {
        guard let (imp, sel) = method(NSTouchBar.self, "presentSystemModalTouchBar:placement:systemTrayItemIdentifier:") else { return }
        unsafeBitCast(imp, to: (@convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSString) -> Void).self)(
            NSTouchBar.self, sel, bar, wide ? 1 : 0, tray.rawValue as NSString)
    }

    static func minimize(_ bar: NSTouchBar) {
        guard let (imp, sel) = method(NSTouchBar.self, "minimizeSystemModalTouchBar:") else { return }
        unsafeBitCast(imp, to: (@convention(c) (AnyClass, Selector, NSTouchBar) -> Void).self)(NSTouchBar.self, sel, bar)
    }

    /// Breite in Punkten: 1004 beim 16", 1085 bei 13" und 15".
    static var width: CGFloat {
        guard let getMain = dlsym(dfr, "DFRTouchBarGetMain"), let getSize = dlsym(dfr, "DFRTouchBarGetScreenSize"),
              let display = unsafeBitCast(getMain, to: (@convention(c) () -> UnsafeMutableRawPointer?).self)() else { return 1004 }
        let w = unsafeBitCast(getSize, to: (@convention(c) (UnsafeMutableRawPointer?) -> CGSize).self)(display).width
        return w > 300 ? w : 1004
    }
}
