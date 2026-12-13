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
    private var statusItem: NSStatusItem?
    private var screenshotShortcutMonitor: Any?

    private var isSettingsScreenshotMode: Bool {
        ProcessInfo.processInfo.arguments.contains("--settings-screenshot")
    }
    
    let settings = DMBSettings()
    let sensorReader = DMBAmbientLightSensorReader(frequency: .fast)
    lazy var sunsetLocationProvider = DMBSunsetLocationProvider(settings: settings)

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
        applyDockIconVisibility()
        configureStatusItem()
        if shouldShowUI || isSettingsScreenshotMode {
            settings.hasLaunchedAppBefore = true
            showSettingsWindow(nil)
        }
        
        switcher.activate()
        brightnessController.activate()
        sunsetLocationProvider.refreshIfAuthorized()
        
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
        if isShowingSettingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        NSApp.setActivationPolicy(.regular)
        
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 650),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.center()
        if !isSettingsScreenshotMode {
            window.setFrameAutosaveName("Settings")
        }
        window.titlebarAppearsTransparent = true
        window.title = "AmbientBuddy Settings"
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.isReleasedWhenClosed = false
        
        let view = SettingsView(isScreenshotMode: isSettingsScreenshotMode)
            .environmentObject(sensorReader)
            .environmentObject(settings)
            .environmentObject(brightnessController)
            .environmentObject(sunsetLocationProvider)
        
        let hostingView = NSHostingView(rootView: view)
        window.contentView = hostingView
        if isSettingsScreenshotMode {
            configureScreenshotWindow(window, hostingView: hostingView)
            installScreenshotShortcut()
        }
        
        window.makeKeyAndOrderFront(nil)
        if isSettingsScreenshotMode, let screen = window.screen ?? NSScreen.main {
            let visibleFrame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: visibleFrame.midX - window.frame.width / 2,
                                          y: visibleFrame.maxY - window.frame.height))
        } else {
            window.center()
        }
        
        NSApp.activate(ignoringOtherApps: true)
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "AmbientBuddy")
            if button.image == nil { button.title = "◐" }
            button.toolTip = "AmbientBuddy"
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: ""))
        menu.items.last?.tag = 1
        menu.addItem(NSMenuItem(title: "Change Theme Automatically", action: #selector(toggleAutomaticTheme(_:)), keyEquivalent: ""))
        menu.items.last?.tag = 2
        menu.addItem(NSMenuItem(title: "Adjust Brightness Based on Ambient Light", action: #selector(toggleAmbientBrightness(_:)), keyEquivalent: ""))
        menu.items.last?.tag = 3
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Open Settings", action: #selector(showSettingsWindow(_:)), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit AmbientBuddy", action: #selector(terminate(_:)), keyEquivalent: ""))
        for menuItem in menu.items where menuItem.action != nil { menuItem.target = self }
        item.menu = menu
        statusItem = item
    }

    private func configureScreenshotWindow(_ window: NSWindow, hostingView: NSHostingView<some View>) {
        hostingView.frame = NSRect(x: 0, y: 0, width: 420, height: 1200)
        hostingView.layoutSubtreeIfNeeded()
        let fullHeight = max(650, ceil(hostingView.fittingSize.height))
        window.setContentSize(NSSize(width: 420, height: fullHeight))
        hostingView.frame = NSRect(x: 0, y: 0, width: 420, height: fullHeight)
        hostingView.layoutSubtreeIfNeeded()
    }

    private func installScreenshotShortcut() {
        guard screenshotShortcutMonitor == nil else { return }
        screenshotShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let modifiers = event.modifierFlags.intersection([.command, .shift])
            guard modifiers == [.command, .shift],
                  event.charactersIgnoringModifiers?.lowercased() == "s" else { return event }
            self?.captureSettingsScreenshot()
            return nil
        }
    }

    private func captureSettingsScreenshot() {
        guard let contentView = window.contentView else { return }
        let captureView = contentView.superview ?? contentView
        captureView.layoutSubtreeIfNeeded()
        let bounds = captureView.bounds
        guard bounds.width > 0, bounds.height > 0,
              let bitmap = captureView.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        captureView.cacheDisplay(in: bounds, to: bitmap)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else { return }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let fileName = "AmbientBuddy-Settings-\(formatter.string(from: Date())).png"
        let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        let fileURL = downloadsURL.appendingPathComponent(fileName)

        do {
            try pngData.write(to: fileURL, options: .atomic)
            let alert = NSAlert()
            alert.messageText = "Settings screenshot saved"
            alert.informativeText = fileURL.path
            alert.addButton(withTitle: "OK")
            alert.runModal()
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private func applyDockIconVisibility() {
        NSApp.setActivationPolicy(settings.isDockIconHidden ? .accessory : .regular)
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        settings.isLaunchAtLoginEnabled.toggle()
    }

    @objc private func toggleAutomaticTheme(_ sender: NSMenuItem) {
        settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled.toggle()
    }

    @objc private func toggleAmbientBrightness(_ sender: NSMenuItem) {
        settings.isAdjustBrightnessBasedOnAmbientLightEnabled.toggle()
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
        alert.messageText = "Quit AmbientBuddy?"
        alert.informativeText = "If you quit AmbientBuddy, it won't be able to monitor ambient light or adjust the system theme and display brightness. Would you like to hide it instead?"
        alert.addButton(withTitle: "Hide AmbientBuddy")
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
        applyDockIconVisibility()
        
        window = nil
    }
    
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.first(where: { $0.tag == 1 })?.state = settings.isLaunchAtLoginEnabled ? .on : .off
        menu.items.first(where: { $0.tag == 2 })?.state = settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled ? .on : .off
        menu.items.first(where: { $0.tag == 3 })?.state = settings.isAdjustBrightnessBasedOnAmbientLightEnabled ? .on : .off
    }
}
