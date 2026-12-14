import Cocoa
import Combine
import os.log

public final class DMBBrightnessController: ObservableObject {
    private let settings: DMBSettings
    private let reader: DMBAmbientLightSensorReader
    private let display: DMBDisplayBrightnessProviding
    private let logger = OSLog(subsystem: kDarkModeBuddyCoreSubsystemName, category: "DMBBrightnessController")
    private var cancellables = Set<AnyCancellable>()
    private var fadeTimer: Timer?
    private var lastFadeTickTime: Date?
    private var lastSampleTime: Date?
    private var lastAppSetBrightness: Double?
    private var manualMismatchChecks = 0
    private var changedDisplay = false
    private var manualOverrideSinceChange = false
    private var isActive = false
    private var lastLoggedTarget: Double?
    private var lastClamshellCheck = Date.distantPast
    private var cachedClamshellClosed = false

    @Published public private(set) var ambient: Double = -1
    @Published public private(set) var smoothedAmbient: Double = -1
    @Published public private(set) var targetBrightness: Double = 0.7
    @Published public private(set) var actualBrightness: Double?
    @Published public private(set) var pausedUntil: Date?
    @Published public private(set) var isPausedByUser = false
    @Published public private(set) var isAvailable = true

    public var isBrightnessControlPaused: Bool {
        isPausedByUser || (pausedUntil.map { $0 > Date() } ?? false)
    }

    public init(settings: DMBSettings,
                reader: DMBAmbientLightSensorReader,
                display: DMBDisplayBrightnessProviding = DMBDisplayBrightness()) {
        self.settings = settings
        self.reader = reader
        self.display = display
        isAvailable = display.currentBrightness() != nil
        targetBrightness = settings.brightnessNormalLevel
    }

    public func activate() {
        guard cancellables.isEmpty else { return }
        reader.$ambientLightValue
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.consumeAmbient(value) }
            .store(in: &cancellables)
        settings.$isAdjustBrightnessBasedOnAmbientLightEnabled
            .receive(on: RunLoop.main)
            .dropFirst()
            .sink { [weak self] enabled in self?.setEnabled(enabled) }
            .store(in: &cancellables)
        settings.$darknessThreshold.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculateTarget() }.store(in: &cancellables)
        settings.$brightnessNormalLevel.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculateTarget(force: true) }.store(in: &cancellables)
        settings.$brightnessMinimumLevel.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculateTarget(force: true) }.store(in: &cancellables)
        settings.$brightnessResponseShape.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculateTarget(force: true) }.store(in: &cancellables)
        settings.$brightnessTransitionRange.receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recalculateTarget(force: true) }.store(in: &cancellables)
        setupWakeHandling()
        if settings.isAdjustBrightnessBasedOnAmbientLightEnabled { setEnabled(true) }
    }

    public func resume() {
        guard settings.isAdjustBrightnessBasedOnAmbientLightEnabled else { return }
        isPausedByUser = false
        pausedUntil = nil
        manualMismatchChecks = 0
        actualBrightness = display.currentBrightness()
        lastAppSetBrightness = actualBrightness
        changedDisplay = false
        guard isAvailable, isActive else { return }
        startFadeTimer()
        logState("active (resumed)")
        recalculateTarget(force: true)
    }

    public func pauseBrightnessControl() {
        guard settings.isAdjustBrightnessBasedOnAmbientLightEnabled,
              isAvailable, isActive, !isBrightnessControlPaused else { return }
        isPausedByUser = true
        pausedUntil = nil
        manualOverrideSinceChange = true
        changedDisplay = false
        actualBrightness = display.currentBrightness()
        lastAppSetBrightness = actualBrightness
        manualMismatchChecks = 0
        fadeTimer?.invalidate()
        fadeTimer = nil
        lastFadeTickTime = nil
        logState("paused (user)")
    }

    public func restoreOnQuit() {
        guard changedDisplay, !manualOverrideSinceChange else { return }
        _ = display.setBrightness(settings.brightnessNormalLevel)
        changedDisplay = false
        logState("restored on quit")
    }

    private func setEnabled(_ enabled: Bool) {
        if enabled {
            isAvailable = display.currentBrightness() != nil
            guard isAvailable else { return }
            settings.captureBrightnessNormalLevelIfNeeded(display.currentBrightness())
            actualBrightness = display.currentBrightness()
            lastAppSetBrightness = actualBrightness
            changedDisplay = false
            manualOverrideSinceChange = false
            pausedUntil = nil
            isActive = true
            isPausedByUser = false
            startFadeTimer()
            recalculateTarget(force: true)
            logState("active")
        } else {
            isActive = false
            fadeTimer?.invalidate()
            fadeTimer = nil
            lastFadeTickTime = nil
            pausedUntil = nil
            isPausedByUser = false
            if changedDisplay && !manualOverrideSinceChange {
                _ = display.setBrightness(settings.brightnessNormalLevel)
                lastAppSetBrightness = settings.brightnessNormalLevel
                actualBrightness = settings.brightnessNormalLevel
                logState("restored")
            }
            changedDisplay = false
        }
    }

    private func startFadeTimer() {
        fadeTimer?.invalidate()
        lastFadeTickTime = Date()
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.fadeTick()
        }
    }

    private func consumeAmbient(_ value: Double) {
        guard value != -1 else { return }
        ambient = value
        let now = Date()
        if smoothedAmbient < 0 {
            smoothedAmbient = value
        } else {
            let elapsed = max(now.timeIntervalSince(lastSampleTime ?? now), 0)
            let alpha = 1 - exp(-elapsed / 20.0)
            smoothedAmbient += alpha * (value - smoothedAmbient)
        }
        lastSampleTime = now
        recalculateTarget()
    }

    private func recalculateTarget(force: Bool = false) {
        guard settings.isAdjustBrightnessBasedOnAmbientLightEnabled else {
            targetBrightness = settings.brightnessNormalLevel
            return
        }
        guard smoothedAmbient >= 0 else { return }
        let next = DMBBrightnessCurve.targetBrightness(
            ambient: smoothedAmbient,
            threshold: settings.darknessThreshold,
            normal: settings.brightnessNormalLevel,
            minimum: settings.brightnessMinimumLevel,
            responseShape: settings.brightnessResponseShape,
            transitionRange: settings.brightnessTransitionRange,
            transitionCenterScale: settings.brightnessTransitionCenterScale
        )
        guard force || abs(next - targetBrightness) >= 0.01 else { return }
        targetBrightness = next
        if lastLoggedTarget == nil || abs(next - (lastLoggedTarget ?? next)) >= 0.01 {
            lastLoggedTarget = next
            os_log("smoothed=%.2f u=%.3f target=%.3f actual=%{public}@", log: logger, type: .debug,
                   smoothedAmbient, normalizedUndershoot, next, actualBrightness.map { String(format: "%.3f", $0) } ?? "unavailable")
        }
    }

    private var normalizedUndershoot: Double {
        DMBBrightnessCurve.normalizedUndershoot(
            ambient: smoothedAmbient,
            threshold: settings.darknessThreshold,
            transitionRange: settings.brightnessTransitionRange,
            transitionCenterScale: settings.brightnessTransitionCenterScale
        )
    }

    private func fadeTick() {
        guard settings.isAdjustBrightnessBasedOnAmbientLightEnabled, isActive, !isPausedByUser else { return }
        let now = Date()
        let elapsed = min(max(now.timeIntervalSince(lastFadeTickTime ?? now), 0), 0.5)
        lastFadeTickTime = now
        if let until = pausedUntil {
            if now >= until {
                resume()
            }
            return
        }
        if now.timeIntervalSince(lastClamshellCheck) >= 1 {
            cachedClamshellClosed = ClamshellStateChecker.isClamshellClosed()
            lastClamshellCheck = now
        }
        guard !cachedClamshellClosed, let actual = display.currentBrightness() else { return }
        actualBrightness = actual
        if let last = lastAppSetBrightness, abs(actual - last) > 0.02 {
            manualMismatchChecks += 1
            if manualMismatchChecks >= 2 {
                pauseForManualAdjustment(actual: actual)
                return
            }
            // Leave the user's value untouched while confirming the second reading.
            return
        } else {
            manualMismatchChecks = 0
        }
        let difference = targetBrightness - actual
        guard abs(difference) > 0.001 else { return }
        let maximumStep = 0.02 * elapsed
        let next = actual + min(max(difference, -maximumStep), maximumStep)
        if display.setBrightness(next) {
            lastAppSetBrightness = next
            actualBrightness = next
            changedDisplay = true
        }
    }

    private func pauseForManualAdjustment(actual: Double) {
        manualOverrideSinceChange = true
        changedDisplay = false
        pausedUntil = Date().addingTimeInterval(30 * 60)
        lastFadeTickTime = Date()
        lastAppSetBrightness = actual
        actualBrightness = actual
        manualMismatchChecks = 0
        logState("paused (manual adjustment)")
    }

    private func setupWakeHandling() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                guard let self, self.settings.isAdjustBrightnessBasedOnAmbientLightEnabled else { return }
                self.reader.update()
                self.lastSampleTime = nil
                if self.pausedUntil == nil { self.recalculateTarget(force: true) }
            }
        }
    }

    private func logState(_ state: String) {
        os_log("state=%{public}@ smoothed=%.2f target=%.3f actual=%{public}@", log: logger, type: .debug,
               state, smoothedAmbient, targetBrightness, actualBrightness.map { String(format: "%.3f", $0) } ?? "unavailable")
    }

    deinit { fadeTimer?.invalidate() }
}
