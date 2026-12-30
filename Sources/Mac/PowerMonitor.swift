import Foundation
import IOKit.ps

// 仅订阅供电来源与系统低电量模式切换，不在渲染循环轮询 IOKit。
final class PowerMonitor: NSObject {
    private var source: CFRunLoopSource?
    private(set) var conserving = false
    var changed: (() -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),
            name:.NSProcessInfoPowerStateDidChange,object:nil)
        source = IOPSNotificationCreateRunLoopSource({ context in
            if let context { Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().refresh() }
        },Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes) }
        refresh()
    }

    @objc private func refresh() {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let battery = IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == kIOPSBatteryPowerValue
        let next = ProcessInfo.processInfo.isLowPowerModeEnabled || battery
        guard next != conserving else { return }
        conserving = next
        changed?()
    }

    #if MIKAN_QA
    func simulate(_ value: Bool) {
        conserving = value
        changed?()
    }
    #endif

    deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
        NotificationCenter.default.removeObserver(self)
    }
}
