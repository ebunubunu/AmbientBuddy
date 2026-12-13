import Cocoa
import Darwin
import os.log

public protocol DMBDisplayBrightnessProviding {
    func currentBrightness() -> Double?
    @discardableResult func setBrightness(_ value: Double) -> Bool
}

/// Private DisplayServices access limited to the built-in panel.
public final class DMBDisplayBrightness: DMBDisplayBrightnessProviding {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private let log = OSLog(subsystem: kDarkModeBuddyCoreSubsystemName, category: "DMBDisplayBrightness")
    private let handle: UnsafeMutableRawPointer?
    private let getFunction: GetBrightness?
    private let setFunction: SetBrightness?

    public init() {
        handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        if let handle {
            getFunction = unsafeBitCast(dlsym(handle, "DisplayServicesGetBrightness"), to: GetBrightness?.self)
            setFunction = unsafeBitCast(dlsym(handle, "DisplayServicesSetBrightness"), to: SetBrightness?.self)
        } else {
            getFunction = nil
            setFunction = nil
        }
        if getFunction == nil || setFunction == nil {
            os_log("DisplayServices brightness symbols unavailable; ambient brightness control disabled", log: log, type: .error)
        }
    }

    deinit { if let handle { dlclose(handle) } }

    private var builtInDisplayID: CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: CGDisplayCount = 0
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }) ??
            (CGDisplayIsBuiltin(CGMainDisplayID()) != 0 ? CGMainDisplayID() : nil)
    }

    public func currentBrightness() -> Double? {
        guard let getFunction, let display = builtInDisplayID else { return nil }
        var value: Float = 0
        guard getFunction(display, &value) == 0 else { return nil }
        return min(max(Double(value), 0), 1)
    }

    @discardableResult public func setBrightness(_ value: Double) -> Bool {
        guard let setFunction, let display = builtInDisplayID else { return false }
        let result = setFunction(display, Float(min(max(value, 0), 1)))
        if result != 0 {
            os_log("DisplayServicesSetBrightness failed: %d", log: log, type: .error, result)
        }
        return result == 0
    }
}
