//
//  AppDelegate.swift
//  DarkModeBuddy
//
//  Created by Guilherme Rambo on 23/02/21.
//

import Cocoa
import SwiftUI
import DarkModeBuddyCore
import os.log

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    var window: NSWindow!
    
    let settings = DMBSettings()
    let sensorReader = DMBAmbientLightSensorReader(frequency: .fast)

    lazy var switcher: DMBSystemAppearanceSwitcher = {
        DMBSystemAppearanceSwitcher(settings: settings, reader: sensorReader)
    }()

    lazy var brightnessController: DMBBrightnessController = {
        DMBBrightnessController(settings: settings, reader: sensorReader)
    }()
    
    private var shouldShowUI: Bool {
        !settings.hasLaunchedAppBefore
        || shouldShowSettingsOnNextLaunch
        || UserDefaults.standard.bool(forKey: "ShowSettings")
    }
    
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        #if DEBUG
        Self.checkBrightnessCurveExamples()
        #endif
        if shouldShowUI {
            settings.hasLaunchedAppBefore = true
            showSettingsWindow(nil)
        }
        
        switcher.activate()
        brightnessController.activate()
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(receivedShutdownNotification),
            name: NSWorkspace.willPowerOffNotification,
            object: nil
        )
    }

    #if DEBUG
    private static func checkBrightnessCurveExamples() {
        let fixtures: [(Double, Double)] = [(80, 0.70), (50, 0.61), (40, 0.57), (25, 0.48), (10, 0.30)]
        for (ambient, expected) in fixtures {
            let actual = DMBBrightnessCurve.targetBrightness(ambient: ambient, threshold: 50,
                                                             normal: 0.70, minimum: 0.30, steepness: 1)
            os_log("Brightness curve check A=%.0f target=%.3f expected≈%.2f", type: .debug, ambient, actual, expected)
            assert(abs(actual - expected) < 0.015)
        }
        assert(DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 2)
               < DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1))
        assert(DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 0.5)
               > DMBBrightnessCurve.targetBrightness(ambient: 40, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1))
        assert(DMBBrightnessCurve.targetBrightness(ambient: 10, threshold: 50, normal: 0.7, minimum: 0.3, steepness: 1) == 0.3)
        assert(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 0, normal: 0.7, minimum: 0.3, steepness: 1) == 0.7)
        assert(DMBBrightnessCurve.targetBrightness(ambient: 20, threshold: 50, normal: 0.7, minimum: 0.9, steepness: 1) == 0.7)
    }
    #endif

    @IBAction func showSettingsWindow(_ sender: Any?) {
        NSApp.setActivationPolicy(.regular)
        
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 650),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.center()
        window.setFrameAutosaveName("Settings")
        window.titlebarAppearsTransparent = true
        window.title = "DarkModeBuddy Brightness Settings"
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.isReleasedWhenClosed = false
        
        let view = SettingsView()
            .environmentObject(sensorReader)
            .environmentObject(settings)
            .environmentObject(brightnessController)
        
        window.contentView = NSHostingView(rootView: view)
        
        window.makeKeyAndOrderFront(nil)
        window.center()
        
        NSApp.activate(ignoringOtherApps: true)
    }
    
    @IBAction func terminate(_ sender: Any?) {
        // No need to confirm on quit if the user's Mac is not supported.
        shouldSkipTerminationConfirmation = !sensorReader.isSensorReady
        
        NSApp.terminate(sender)
    }

    private var isShowingSettingsWindow: Bool {
        guard let window = window else { return false }
        return window.isVisible
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !isShowingSettingsWindow else { return true }
        
        showSettingsWindow(nil)
        
        return true
    }
    
    private var shouldShowSettingsOnNextLaunch: Bool {
        get {
            let value = UserDefaults.standard.bool(forKey: #function)
            
            if value {
                // Reset flag
                UserDefaults.standard.set(false, forKey: #function)
            }
            
            return value
        }
        set {
            UserDefaults.standard.set(newValue, forKey: #function)
            UserDefaults.standard.synchronize()
        }
    }
    
    private var shouldSkipTerminationConfirmation = false
    
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !shouldSkipTerminationConfirmation else { return .terminateNow }

        let alert = NSAlert()
        alert.messageText = "Quit DarkModeBuddy?"
        alert.informativeText = "If you quit DarkModeBuddy, it won't be able to monitor your ambient light level and change the system theme automatically. Would you like to hide DarkModeBuddy instead?"
        alert.addButton(withTitle: "Hide DarkModeBuddy")
        alert.addButton(withTitle: "Quit")

        let result = alert.runModal()

        if result == .alertSecondButtonReturn {
            return .terminateNow
        } else {
            window?.close()
            
            return .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        brightnessController.restoreOnQuit()
    }
    
    @objc func receivedShutdownNotification(_ note: Notification) {
        shouldSkipTerminationConfirmation = true
    }

}

extension AppDelegate: NSWindowDelegate {

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        
        window = nil
    }
    
}
