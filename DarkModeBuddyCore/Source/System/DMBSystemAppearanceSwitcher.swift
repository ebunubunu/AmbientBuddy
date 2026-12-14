//
//  DMBSystemAppearanceSwitcher.swift
//  DarkModeBuddyCore
//
//  Created by Guilherme Rambo on 23/02/21.
//

import Cocoa
import Combine
import os.log

public final class DMBSystemAppearanceSwitcher: ObservableObject {
    
    enum Appearance: Int32, CustomStringConvertible {
        case light
        case dark
        
        var description: String {
            switch self {
            case .dark:
                return "Dark"
            case .light:
                return "Light"
            }
        }
        
        static var current: Appearance { Appearance(rawValue: SLSGetAppearanceThemeLegacy()) ?? .light }
    }
    
    private let log = OSLog(subsystem: kDarkModeBuddyCoreSubsystemName, category: String(describing: DMBSystemAppearanceSwitcher.self))
    
    let settings: DMBSettings
    let reader: DMBAmbientLightSensorReader
    
    private var cancellables = Set<AnyCancellable>()
    private var sunriseTimer: Timer?
    private var isScreenAsleep = false
    private var screenStateChangeGeneration = 0
    
    public init(settings: DMBSettings,
                reader: DMBAmbientLightSensorReader = DMBAmbientLightSensorReader(frequency: .fast))
    {
        self.settings = settings
        self.reader = reader
    }
    
    public func activate() {
        reader.$ambientLightValue.sink { [weak self] newValue in
            self?.ambientLightChanged(to: newValue)
        }.store(in: &cancellables)
        
        settings.$darknessThresholdIntervalInSeconds.sink { [weak self] _ in
            self?.reset()
        }.store(in: &cancellables)
        
        settings.$darknessThreshold.sink { [weak self] _ in
            self?.reset()
        }.store(in: &cancellables)

        settings.$isDarkThemeLockedAfterSunset
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reset()
                self?.scheduleNextSunriseCheck()
            }
            .store(in: &cancellables)

        settings.$sunsetLocation
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reset()
                self?.scheduleNextSunriseCheck()
            }
            .store(in: &cancellables)

        settings.$isChangeSystemAppearanceBasedOnAmbientLightEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleNextSunriseCheck() }
            .store(in: &cancellables)
        
        setupUpdateAppearanceOnWake()
        setupScreenSleepHandling()
        
        reader.activate()
        scheduleNextSunriseCheck()
    }
    
    private func setupUpdateAppearanceOnWake() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                self?.scheduleNextSunriseCheck()
                self?.attemptAppearanceChangeOnWake()
            }
        }
    }

    private func setupScreenSleepHandling() {
        let notificationCenter = NSWorkspace.shared.notificationCenter
        notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification,
                                       object: nil,
                                       queue: .main) { [weak self] _ in
            self?.screenDidSleep()
        }
        notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                       object: nil,
                                       queue: .main) { [weak self] _ in
            self?.screenDidWake()
        }
    }

    private func screenDidSleep() {
        screenStateChangeGeneration += 1
        isScreenAsleep = true
        candidateAppearance = nil
        cancelScheduledApperanceChange()
        os_log("Pausing automatic appearance changes while screens are asleep", log: log, type: .debug)
    }

    private func screenDidWake() {
        screenStateChangeGeneration += 1
        let generation = screenStateChangeGeneration
        // Give the ambient light sensor a moment to settle after the display turns on.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.screenStateChangeGeneration == generation else { return }
            self.isScreenAsleep = false
            self.reader.update()
            self.evaluateAmbientLight(with: self.reader.ambientLightValue)
        }
    }
    
    private func attemptAppearanceChangeOnWake() {
        guard !isScreenAsleep, settings.isImmediateChangeOnComputerWakeEnabled else { return }
        
        reader.update()
        
        os_log("%{public}@ %.2f", log: log, type: .debug, #function, reader.ambientLightValue)
        
        if reader.ambientLightValue < settings.darknessThreshold {
            changeSystemAppearance(to: .dark)
        } else {
            changeSystemAppearance(to: .light)
        }
    }
    
    private func reset() {
        candidateAppearance = nil
        cancelScheduledApperanceChange()
        
        evaluateAmbientLight(with: reader.ambientLightValue)
    }
    
    /// The current appearance that we'll change to, assuming the conditions stay favorable.
    private var candidateAppearance: Appearance?
    
    /// Scheduled appearance change, might be cancelled if conditions change.
    private var changeAppearanceWorkItem: DispatchWorkItem?
    
    private func ambientLightChanged(to value: Double) {
        guard abs(value - reader.ambientLightValue) > settings.ambientLightSmoothingConstant else { return }
        
        os_log("%{public}@ %.2f", log: log, type: .debug, #function, value)

        evaluateAmbientLight(with: value)
    }
    
    private func cancelScheduledApperanceChange() {
        guard changeAppearanceWorkItem != nil else { return }
        
        changeAppearanceWorkItem?.cancel()
        changeAppearanceWorkItem = nil
        
        os_log("Cancelled scheduled appearance change", log: self.log, type: .debug)
    }
    
    private func evaluateAmbientLight(with value: Double) {
        #if DEBUG
        os_log("%{public}@ %{public}.2f", log: log, type: .debug, #function, value)
        #endif
        
        guard !isScreenAsleep, value != -1 else { return }
        
        let newAppearance: Appearance
        
        if value < settings.darknessThreshold {
            newAppearance = .dark
        } else {
            if Appearance.current == .dark {
                guard value > (settings.darknessThreshold + settings.extraThresholdBeforeRevertingToLightMode) else {
                    return
                }
            }
            newAppearance = .light
        }

        if newAppearance == .light && isSunsetLockActive {
            cancelScheduledApperanceChange()
            candidateAppearance = nil
            return
        }
        
        guard newAppearance != candidateAppearance else { return }
        candidateAppearance = newAppearance
        
        cancelScheduledApperanceChange()
        
        guard newAppearance != .current else { return }

        os_log("New candidate appearance is %@", log: self.log, type: .debug, newAppearance.description)
        
        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.changeSystemAppearance(to: newAppearance)
        }
        changeAppearanceWorkItem = workItem
        
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.darknessThresholdIntervalInSeconds, execute: workItem)
        
        os_log("Scheduled appearance change to %{public}@ for %{public}@, if conditions remain favorable (interval = %{public}.2f)", log: self.log, type: .debug, newAppearance.description, Date().addingTimeInterval(settings.darknessThresholdIntervalInSeconds).description, settings.darknessThresholdIntervalInSeconds)
    }
    
    private func changeSystemAppearance(to newAppearance: Appearance) {
        guard !isScreenAsleep else { return }
        guard newAppearance != .current else { return }

        if newAppearance == .light && isSunsetLockActive {
            candidateAppearance = nil
            os_log("Keeping Dark Mode active until sunrise", log: log, type: .debug)
            return
        }
        
        if settings.isDisableAppearanceChangeInClamshellModeEnabled {
            guard !ClamshellStateChecker.isClamshellClosed() else {
                os_log("Skipping appearance change because the Mac is in clamshell mode", log: self.log, type: .debug)
                return
            }
        }

        os_log("%{public}@ %{public}@", log: log, type: .debug, #function, newAppearance.description)
        
        guard settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled else {
            os_log("Automatic appearance change disabled in settings", log: self.log, type: .debug)
            return
        }
        
        SLSSetAppearanceThemeLegacy(newAppearance.rawValue)
    }

    private var isSunsetLockActive: Bool {
        guard settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled,
              settings.isDarkThemeLockedAfterSunset,
              let location = settings.sunsetLocation else { return false }
        return DMBSunsetCalculator.isAfterSunset(latitude: location.latitude,
                                                longitude: location.longitude)
    }

    private func scheduleNextSunriseCheck() {
        sunriseTimer?.invalidate()
        sunriseTimer = nil

        guard settings.isDarkThemeLockedAfterSunset,
              let location = settings.sunsetLocation,
              let sunrise = DMBSunsetCalculator.nextSunrise(after: Date(),
                                                            latitude: location.latitude,
                                                            longitude: location.longitude) else { return }

        let interval = max(1, sunrise.timeIntervalSinceNow)
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.sunriseTimer = nil
            self.cancelScheduledApperanceChange()
            self.candidateAppearance = nil
            self.reader.update()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.settings.isDarkThemeLockedAfterSunset else { return }
                self.evaluateAmbientLight(with: self.reader.ambientLightValue)
                self.scheduleNextSunriseCheck()
            }
        }
        timer.tolerance = min(5, interval * 0.01)
        sunriseTimer = timer
    }
    
}
