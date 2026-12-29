import AppKit

// Use public metadata only. Never capture a screen or ask other apps for
// document names, text, titles or pixel data. Unknown cursors are neutral.
struct DesktopHints {
    private var nextCursor: Double = 0
    private var nextWindow: Double = 0

    mutating func invalidate() { nextWindow = 0; nextCursor = 0 }

    mutating func update(_ context: inout DesktopContext, now: Double, checkWindow: Bool,
                         bounds: V4, options: Options, typing: Typing) {
        if now >= nextCursor {
            nextCursor = now + 0.10
            context.pointer = Self.role(NSCursor.currentSystem)
        }
        if !checkWindow {
            nextWindow = 0
            context.window = nil
            context.editor = nil
        } else if now >= nextWindow {
            let unit = options.unit
            nextWindow = now + 0.52
            context.window = Self.window()
            let pad=V2(options.coat.longHair ? 2.96 : 2.4,2.83)*unit
            let low=V2(bounds.x,bounds.y)+pad, high=V2(bounds.z,bounds.w)-pad
            let top=context.ledge(near:(low+high)/2,low:low,high:high,unit:unit,allowEditor:false)
            context.editor = top == nil && options.habits.canType ? typing.focusedBounds() : nil
        }
    }
    static func role(_ cursor: NSCursor?) -> PointerRole {
        guard let cursor else { return .arrow }
        if [NSCursor.iBeam,.iBeamCursorForVerticalLayout].contains(cursor) { return .text }
        if cursor == .pointingHand || cursor == .openHand { return .hand }
        if cursor == .closedHand || cursor == .dragCopy || cursor == .dragLink { return .drag }
        if cursor == .operationNotAllowed { return .forbidden }
        if [NSCursor.crosshair,.resizeLeftRight,.resizeUpDown,.resizeRight,.resizeLeft,
            .resizeUp,.resizeDown].contains(cursor) { return .precision }
        if #available(macOS 15.0, *), [NSCursor.zoomIn,.zoomOut,.columnResize,.rowResize].contains(cursor) {
            return .precision
        }
        return .arrow
    }

    static func window() -> V4? {
        // Our own normal settings window is eligible too. The transparent
        // status-level overlay is excluded by the window-layer check.
        guard let front=NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return bounds(of:front)
    }
    static func bounds(of front:pid_t) -> V4? {
        let query: CGWindowListOption = [.optionOnScreenOnly,.excludeDesktopElements]
        guard let top = NSScreen.screens.first?.frame.maxY,
              let windows = CGWindowListCopyWindowInfo(query,kCGNullWindowID) as? [[String:Any]] else { return nil }
        for item in windows {
            guard item[kCGWindowOwnerPID as String] as? pid_t == front,
                  item[kCGWindowLayer as String] as? Int == 0,
                  let raw = item[kCGWindowBounds as String] as? [String:Any],
                  let r = CGRect(dictionaryRepresentation:raw as CFDictionary),
                  r.width >= 220, r.height >= 110, !r.isInfinite else { continue }
            return V4(Float(r.minX),Float(top-r.maxY),Float(r.maxX),Float(top-r.minY))
        }
        return nil
    }
}
