//
//  DMBSettings.swift
//  DarkModeBuddyCore
//
//  Created by Guilherme Rambo on 23/02/21.
//

import Foundation
import SwiftUI

public struct DMBLocationCoordinate: Codable, Equatable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public final class DMBSettings: ObservableObject {
    
    private struct Keys {
        static let darknessThreshold = "darknessThreshold"
        static let isChangeSystemAppearanceBasedOnAmbientLightEnabled = "isChangeSystemAppearanceBasedOnAmbientLightEnabled"
        static let darknessThresholdIntervalInSeconds = "darknessThresholdIntervalInSeconds"
        static let ambientLightSmoothingConstant = "ambientLightSmoothingConstant"
        static let hasLaunchedAppBefore = "hasLaunchedAppBefore"
        static let disableAppearanceChangeInClamshellMode = "disableAppearanceChangeInClamshellMode"
        static let enableImmediateChangeOnComputerWake = "enableImmediateChangeOnComputerWake"
        static let extraThresholdBeforeRevertingToLightMode = "extraThresholdBeforeRevertingToLightMode"
        static let isAdjustBrightnessBasedOnAmbientLightEnabled = "isAdjustBrightnessBasedOnAmbientLightEnabled"
        static let brightnessNormalLevel = "brightnessNormalLevel"
        static let brightnessMinimumLevel = "brightnessMinimumLevel"
        static let legacyBrightnessCurveSteepness = "brightnessCurveSteepness"
        static let brightnessResponseShape = "brightnessResponseShape"
        static let hasCapturedBrightnessNormalLevel = "hasCapturedBrightnessNormalLevel"
        static let isDockIconHidden = "isDockIconHidden"
        static let legacyBrightnessAmbientResponseFactor = "brightnessAmbientResponseFactor"
        static let intermediateBrightnessDarkEndpointScale = "brightnessDarkEndpointScale"
        static let brightnessTransitionCenterScale = "brightnessTransitionCenterScale"
        static let brightnessTransitionRange = "brightnessTransitionRange"
        static let isDarkThemeLockedAfterSunset = "isDarkThemeLockedAfterSunset"
        static let sunsetLocation = "sunsetLocation"
        
        static let defaultDarknessThreshold: Double = {
            DMBAmbientLightSensor.hardwareUsesLegacySensor() ? 20.0 : 52.0
        }()

        static let defaultAmbientLightSmoothingConstant: Double = {
            DMBAmbientLightSensor.hardwareUsesLegacySensor() ? 5.0 : 3.0
        }()
        
        static let defaultExtraThresholdBeforeRevertingToLightMode: Double = {
            DMBAmbientLightSensor.hardwareUsesLegacySensor() ? 30.0 : 10.0
        }()

        static let defaultDarknessThresholdIntervalInSeconds = 60.0
    }
    
    private let defaults: UserDefaults

    let isPreviewing: Bool
    
    public init(forPreview isPreviewing: Bool = false, defaults: UserDefaults = .standard) {
        self.isPreviewing = isPreviewing
        self.defaults = defaults
        
        defaults.register(defaults: [
            Keys.darknessThreshold: Keys.defaultDarknessThreshold,
            Keys.isChangeSystemAppearanceBasedOnAmbientLightEnabled: true,
            Keys.darknessThresholdIntervalInSeconds: Keys.defaultDarknessThresholdIntervalInSeconds,
            Keys.ambientLightSmoothingConstant: Keys.defaultAmbientLightSmoothingConstant,
            Keys.disableAppearanceChangeInClamshellMode: true,
            Keys.enableImmediateChangeOnComputerWake: true,
            Keys.extraThresholdBeforeRevertingToLightMode: Keys.defaultExtraThresholdBeforeRevertingToLightMode,
            Keys.isAdjustBrightnessBasedOnAmbientLightEnabled: false,
            Keys.brightnessNormalLevel: 0.7,
            Keys.brightnessMinimumLevel: 0.30,
            Keys.legacyBrightnessCurveSteepness: 1.0,
            Keys.isDockIconHidden: true,
            Keys.brightnessTransitionRange: 1.0,
            Keys.isDarkThemeLockedAfterSunset: false
        ])
        
        self.isChangeSystemAppearanceBasedOnAmbientLightEnabled = defaults.bool(forKey: Keys.isChangeSystemAppearanceBasedOnAmbientLightEnabled)
        self.hasLaunchedAppBefore = defaults.bool(forKey: Keys.hasLaunchedAppBefore)
        // Clamp to the slider's 0...1000 lux range; older versions allowed
        // thresholds up to 30000.
        self.darknessThreshold = min(max(defaults.optionalDoubleValue(forKey: Keys.darknessThreshold) ?? Keys.defaultDarknessThreshold, 0), 1000)
        self.darknessThresholdIntervalInSeconds = defaults.optionalDoubleValue(forKey: Keys.darknessThresholdIntervalInSeconds) ?? Keys.defaultDarknessThresholdIntervalInSeconds
        self.ambientLightSmoothingConstant = defaults.optionalDoubleValue(forKey: Keys.ambientLightSmoothingConstant) ?? Keys.defaultAmbientLightSmoothingConstant
        self.extraThresholdBeforeRevertingToLightMode = defaults.optionalDoubleValue(forKey: Keys.extraThresholdBeforeRevertingToLightMode) ?? Keys.defaultExtraThresholdBeforeRevertingToLightMode
        self.isAdjustBrightnessBasedOnAmbientLightEnabled = defaults.bool(forKey: Keys.isAdjustBrightnessBasedOnAmbientLightEnabled)
        self.brightnessNormalLevel = defaults.optionalDoubleValue(forKey: Keys.brightnessNormalLevel) ?? 0.7
        self.brightnessMinimumLevel = defaults.optionalDoubleValue(forKey: Keys.brightnessMinimumLevel) ?? 0.30
        let migratedResponseShape = defaults.optionalDoubleValue(forKey: Keys.brightnessResponseShape) ?? {
            let legacyValue = min(max(defaults.optionalDoubleValue(forKey: Keys.legacyBrightnessCurveSteepness) ?? 1.0,
                                      0.5), 2.0)
            return legacyValue <= 1 ? (legacyValue - 1) / 0.5 : legacyValue - 1
        }()
        let responseShape = min(max(migratedResponseShape, DMBBrightnessCurve.responseShapeRange.lowerBound),
                                DMBBrightnessCurve.responseShapeRange.upperBound)
        self.brightnessResponseShape = responseShape
        if defaults.object(forKey: Keys.brightnessResponseShape) == nil {
            defaults.set(responseShape, forKey: Keys.brightnessResponseShape)
        }
        self.isDockIconHidden = defaults.bool(forKey: Keys.isDockIconHidden)
        let migratedTransitionCenterScale = defaults.optionalDoubleValue(forKey: Keys.brightnessTransitionCenterScale)
            ?? defaults.optionalDoubleValue(forKey: Keys.intermediateBrightnessDarkEndpointScale)
            ?? defaults.optionalDoubleValue(forKey: Keys.legacyBrightnessAmbientResponseFactor)
            ?? 1.0
        let transitionCenterScale = min(max(migratedTransitionCenterScale,
                                            DMBBrightnessCurve.transitionCenterScaleRange.lowerBound),
                                        DMBBrightnessCurve.transitionCenterScaleRange.upperBound)
        self.brightnessTransitionCenterScale = transitionCenterScale
        self.brightnessTransitionRange = defaults.optionalDoubleValue(forKey: Keys.brightnessTransitionRange) ?? 1.0
        if defaults.object(forKey: Keys.brightnessTransitionCenterScale) == nil {
            defaults.set(transitionCenterScale, forKey: Keys.brightnessTransitionCenterScale)
        }
        self.isDarkThemeLockedAfterSunset = defaults.bool(forKey: Keys.isDarkThemeLockedAfterSunset)
        if let locationData = defaults.data(forKey: Keys.sunsetLocation) {
            self.sunsetLocation = try? JSONDecoder().decode(DMBLocationCoordinate.self, from: locationData)
        } else {
            self.sunsetLocation = nil
        }
        
        if isPreviewing {
            self.isLaunchAtLoginEnabled = false
        } else {
            self.isLaunchAtLoginEnabled = Self.isAppInLoginItems
            
            SharedFileList.sessionLoginItems().changeHandler = { [weak self] _ in
                self?.updateLaunchAtLoginEnabled()
            }
        }
    }
    
    var isDisableAppearanceChangeInClamshellModeEnabled: Bool {
        defaults.bool(forKey: Keys.disableAppearanceChangeInClamshellMode)
    }
    
    var isImmediateChangeOnComputerWakeEnabled: Bool {
        defaults.bool(forKey: Keys.enableImmediateChangeOnComputerWake)
    }
    
    @Published public var hasLaunchedAppBefore: Bool {
        didSet {
            defaults.set(
                hasLaunchedAppBefore,
                forKey: Keys.hasLaunchedAppBefore
            )
        }
    }
    
    /// Whether to change system appearance automatically based on ambient light.
    @Published public var isChangeSystemAppearanceBasedOnAmbientLightEnabled: Bool {
        didSet {
            defaults.set(
                isChangeSystemAppearanceBasedOnAmbientLightEnabled,
                forKey: Keys.isChangeSystemAppearanceBasedOnAmbientLightEnabled
            )
        }
    }
    
    /// The threshold below which the ambient light is considered "dark".
    @Published public var darknessThreshold: Double {
        didSet {
            defaults.set(
                darknessThreshold,
                forKey: Keys.darknessThreshold
            )
        }
    }
    
    /// For how long the ambient light must be below `darknessThreshold` or above
    /// it for the system appearance to be changed based on that.
    @Published public var darknessThresholdIntervalInSeconds: TimeInterval {
        didSet {
            defaults.set(
                darknessThresholdIntervalInSeconds,
                forKey: Keys.darknessThresholdIntervalInSeconds
            )
        }
    }
    
    /// Changes in ambient light will be ignored if the change is less than this amount.
    /// Not currently exposed in the UI.
    @Published public var ambientLightSmoothingConstant: Double {
        didSet {
            defaults.set(
                ambientLightSmoothingConstant,
                forKey: Keys.ambientLightSmoothingConstant
            )
        }
    }
    
    /// When reverting from Dark Mode to Light Mode, the ambient light level must be
    /// above the user's `darknessThreshold` plus this additional threshold,
    /// in order to prevent frequent changes when at the edge of the transition.
    @Published public var extraThresholdBeforeRevertingToLightMode: Double {
        didSet {
            defaults.set(
                extraThresholdBeforeRevertingToLightMode,
                forKey: Keys.extraThresholdBeforeRevertingToLightMode
            )
        }
    }

    @Published public var isAdjustBrightnessBasedOnAmbientLightEnabled: Bool {
        didSet { defaults.set(isAdjustBrightnessBasedOnAmbientLightEnabled, forKey: Keys.isAdjustBrightnessBasedOnAmbientLightEnabled) }
    }

    @Published public var isDockIconHidden: Bool {
        didSet { defaults.set(isDockIconHidden, forKey: Keys.isDockIconHidden) }
    }

    @Published public var isDarkThemeLockedAfterSunset: Bool {
        didSet { defaults.set(isDarkThemeLockedAfterSunset, forKey: Keys.isDarkThemeLockedAfterSunset) }
    }

    @Published public var sunsetLocation: DMBLocationCoordinate? {
        didSet {
            guard let sunsetLocation,
                  let data = try? JSONEncoder().encode(sunsetLocation) else {
                defaults.removeObject(forKey: Keys.sunsetLocation)
                return
            }
            defaults.set(data, forKey: Keys.sunsetLocation)
        }
    }

    @Published public var brightnessNormalLevel: Double {
        didSet {
            let normal = min(max(brightnessNormalLevel, 0), 1)
            defaults.set(normal, forKey: Keys.brightnessNormalLevel)
            if brightnessMinimumLevel > normal {
                brightnessMinimumLevel = normalizedBrightnessMinimum(normal)
            }
        }
    }

    @Published public var brightnessMinimumLevel: Double {
        didSet {
            let minimum = normalizedBrightnessMinimum(brightnessMinimumLevel)
            defaults.set(minimum, forKey: Keys.brightnessMinimumLevel)
        }
    }

    @Published public var brightnessResponseShape: Double {
        didSet {
            defaults.set(min(max(brightnessResponseShape,
                                 DMBBrightnessCurve.responseShapeRange.lowerBound),
                             DMBBrightnessCurve.responseShapeRange.upperBound),
                         forKey: Keys.brightnessResponseShape)
        }
    }

    @Published public private(set) var brightnessTransitionCenterScale: Double {
        didSet {
            defaults.set(min(max(brightnessTransitionCenterScale,
                                 DMBBrightnessCurve.transitionCenterScaleRange.lowerBound),
                             DMBBrightnessCurve.transitionCenterScaleRange.upperBound),
                         forKey: Keys.brightnessTransitionCenterScale)
        }
    }

    @Published public var brightnessTransitionRange: Double {
        didSet {
            defaults.set(min(max(brightnessTransitionRange,
                                 DMBBrightnessCurve.transitionRangeMultiplierRange.lowerBound),
                             DMBBrightnessCurve.transitionRangeMultiplierRange.upperBound),
                         forKey: Keys.brightnessTransitionRange)
        }
    }

    /// Captures the current display level once, when ambient brightness is first enabled.
    public func captureBrightnessNormalLevelIfNeeded(_ value: Double?) {
        guard !defaults.bool(forKey: Keys.hasCapturedBrightnessNormalLevel) else { return }
        if let value { brightnessNormalLevel = min(max(value, 0), 1) }
        else { brightnessNormalLevel = 0.7 }
        defaults.set(true, forKey: Keys.hasCapturedBrightnessNormalLevel)
    }

    public func resetBrightnessSettings() {
        isAdjustBrightnessBasedOnAmbientLightEnabled = false
        brightnessNormalLevel = 0.7
        brightnessMinimumLevel = 0.30
        brightnessResponseShape = 0
        brightnessTransitionCenterScale = 1.0
        brightnessTransitionRange = 1.0
        defaults.set(false, forKey: Keys.hasCapturedBrightnessNormalLevel)
    }

    private func normalizedBrightnessMinimum(_ value: Double) -> Double {
        let upperBound = min(max(brightnessNormalLevel, 0), 0.8)
        return upperBound < 0.05 ? upperBound : min(max(value, 0.05), upperBound)
    }
    
    // MARK: - Launch at login
    
    private static var isAppInLoginItems: Bool {
        SharedFileList.sessionLoginItems().containsItem(Self.appURL)
    }
    
    private func updateLaunchAtLoginEnabled() {
        isLaunchAtLoginEnabled = Self.isAppInLoginItems
    }
    
    private static var appURL: URL { Bundle.main.bundleURL }
    
    @Published public var isLaunchAtLoginEnabled: Bool {
        didSet {
            guard !isPreviewing else { return }

            guard isLaunchAtLoginEnabled != oldValue else { return }

            if isLaunchAtLoginEnabled {
                SharedFileList.sessionLoginItems().addItem(Self.appURL)
            } else {
                SharedFileList.sessionLoginItems().removeItem(Self.appURL)
            }
        }
    }
    
}

fileprivate extension UserDefaults {
    func optionalDoubleValue(forKey key: String) -> Double? {
        guard let number = object(forKey: key) as? NSNumber else { return nil }
        return number.doubleValue
    }
}
