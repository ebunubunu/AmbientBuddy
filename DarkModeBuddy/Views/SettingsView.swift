//
//  SettingsView.swift
//  DarkModeBuddy
//
//  Created by Guilherme Rambo on 23/02/21.
//

import SwiftUI
import DarkModeBuddyCore

struct SettingsView: View {
    @EnvironmentObject var reader: DMBAmbientLightSensorReader
    @EnvironmentObject var settings: DMBSettings
    @EnvironmentObject var brightness: DMBBrightnessController
    @EnvironmentObject var sunsetLocationProvider: DMBSunsetLocationProvider

    let isScreenshotMode: Bool

    init(isScreenshotMode: Bool = false) {
        self.isScreenshotMode = isScreenshotMode
    }

    private let darknessInterval: ClosedRange<Double> = 0...30000

    // Slider geometry: 80% of the track covers 0...6000 (fine control over the
    // useful indoor range), the remaining 20% covers 6000...30000 for bright
    // rooms and direct daylight.
    private let darknessSliderBreakpointPosition: Double = 0.8
    private let darknessSliderBreakpointValue: Double = 6000

    private func value(forSliderPosition position: Double) -> Double {
        let bp = darknessSliderBreakpointPosition
        let bv = darknessSliderBreakpointValue
        let maxV = darknessInterval.upperBound
        if position <= bp {
            return (position / bp) * bv
        } else {
            return bv + ((position - bp) / (1 - bp)) * (maxV - bv)
        }
    }

    private func sliderPosition(forValue value: Double) -> Double {
        let bp = darknessSliderBreakpointPosition
        let bv = darknessSliderBreakpointValue
        let maxV = darknessInterval.upperBound
        if value <= bv {
            return (value / bv) * bp
        } else {
            return bp + ((value - bv) / (maxV - bv)) * (1 - bp)
        }
    }

    private var darknessThresholdSliderBinding: Binding<Double> {
        Binding(
            get: { sliderPosition(forValue: settings.darknessThreshold) },
            set: { settings.darknessThreshold = value(forSliderPosition: $0) }
        )
    }

    @State private var isShowingDarknessValueOutOfBoundsAlert = false
    @State private var isEditingAmbientLightLevelManually = false
    @State private var editingAmbientLightManuallyTextFieldStore = ""
    
    var body: some View {
        Group {
            if reader.isSensorReady {
                settingsControls
            } else {
                UnsupportedMacView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isScreenshotMode ? nil : .infinity)
        .padding([.top, .bottom])
        .padding([.leading, .trailing], 22)
        .onAppear {
            reader.activate()
            sunsetLocationProvider.refreshIfAuthorized()
        }
        .onChange(of: settings.isDockIconHidden) { hidden in
            NSApp.setActivationPolicy(hidden ? .accessory : .regular)
        }
    }
    
    private var settingsControls: some View {
        Group {
            if isScreenshotMode {
                settingsControlsContent
            } else {
                ScrollView { settingsControlsContent }
                    .padding(.trailing, -22)
            }
        }
    }

    private var settingsControlsContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            Toggle(
                "Launch at Login",
                isOn: $settings.isLaunchAtLoginEnabled
            )

            Toggle(
                "Hide Icon from Dock and App Switcher",
                isOn: $settings.isDockIconHidden
            )
            
            Toggle(
                "Change Theme Automatically",
                isOn: $settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled
            )

            VStack(alignment: .leading, spacing: 6) {
                Toggle("Lock Dark Theme After Sunset", isOn: $settings.isDarkThemeLockedAfterSunset)
                    .disabled(!settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled)
                    .onChange(of: settings.isDarkThemeLockedAfterSunset) { enabled in
                        if enabled { sunsetLocationProvider.requestCurrentLocation() }
                    }

                HStack(alignment: .firstTextBaseline) {
                    Text("Current Location")
                    Spacer()
                    Text(sunsetLocationProvider.locationDescription)
                        .font(.system(size: 11))
                        .foregroundColor(Color(NSColor.secondaryLabelColor))
                        .lineLimit(1)
                    Button("Update") { sunsetLocationProvider.requestCurrentLocation() }
                        .controlSize(.small)
                }

                Text("After local sunset, AmbientBuddy won't switch from Dark to Light until sunrise. It won't force Dark Mode at sunset.")
                    .font(.system(size: 10))
                    .foregroundColor(Color(NSColor.tertiaryLabelColor))
                Text("Sunrise and sunset use the Mac's current time zone.")
                    .font(.system(size: 10))
                    .foregroundColor(Color(NSColor.tertiaryLabelColor))
            }
            
            Group {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Go Dark When Ambient Light Falls Below:")
                    
                    HStack(alignment: .firstTextBaseline) {
                        Slider(value: darknessThresholdSliderBinding, in: 0...1)
                            .frame(maxWidth: 300)
                        if isEditingAmbientLightLevelManually {
                            TextField("", text: $editingAmbientLightManuallyTextFieldStore, onCommit: {
                                guard let newValue = Double(editingAmbientLightManuallyTextFieldStore),
                                      newValue >= darknessInterval.lowerBound,
                                      newValue <= darknessInterval.upperBound else {
                                    isShowingDarknessValueOutOfBoundsAlert = true
                                    return
                                }
                                settings.darknessThreshold = newValue
                                isEditingAmbientLightLevelManually = false
                            })
                            .frame(maxWidth: 40)
                        } else {
                            Text("\(settings.darknessThreshold.formattedNoFractionDigits)")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .onTapGesture(count: 2) {
                                    self.editingAmbientLightManuallyTextFieldStore = "\(settings.darknessThreshold.formattedNoFractionDigits)"
                                    isEditingAmbientLightLevelManually = true
                                }
                        }
                    }
                    .alert(isPresented: $isShowingDarknessValueOutOfBoundsAlert) {
                        Alert(title: Text("Error"),
                              message: Text("The threshold value must be in the interval [\(darknessInterval.lowerBound.formattedNoFractionDigits), \(darknessInterval.upperBound.formattedNoFractionDigits)]"),
                              dismissButton: .default(Text("OK")))
                    }
                    
                    HStack(alignment: .firstTextBaseline) {
                        Text("Current Ambient Light Level:")
                        Text("\(reader.ambientLightValue.formattedNoFractionDigits)")
                            .font(.system(size: 12).monospacedDigit())
                    }
                    .font(.system(size: 12))
                    .foregroundColor(Color(NSColor.secondaryLabelColor))
                    
                    
                    Text("Delay Time:")
                        .padding(.top, 22)
                    
                    HStack(alignment: .firstTextBaseline) {
                        Slider(value: $settings.darknessThresholdIntervalInSeconds, in: 15...600, step: 15)
                        Text(settings.darknessThresholdIntervalInSeconds.formattedTime)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .frame(width: 50, alignment: .trailing)
                    }
                }
            }
            .disabled(!settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled)
            
            Text(settings.currentSettingsDescription)
                .font(.system(size: 11))
                .foregroundColor(Color(NSColor.tertiaryLabelColor))
//                .multilineTextAlignment(.center)
                .lineLimit(nil)

            Divider()

            brightnessControls
        }
        .padding(.trailing, isScreenshotMode ? 0 : 24)
        .background {
            if !isScreenshotMode {
                SettingsScrollerOffset()
                    .frame(width: 1, height: 1)
                    .opacity(0)
                    .allowsHitTesting(false)
            }
        }
    }

    private var brightnessControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Brightness").font(.headline)
            Toggle("Adjust Brightness Based on Ambient Light", isOn: $settings.isAdjustBrightnessBasedOnAmbientLightEnabled)

            VStack(alignment: .leading, spacing: 8) {
                brightnessSlider("Normal", value: $settings.brightnessNormalLevel, range: 0...1)
                brightnessSlider("Minimum", value: $settings.brightnessMinimumLevel,
                                 range: brightnessMinimumRange)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Curve Steepness")
                    Slider(value: $settings.brightnessCurveSteepness, in: 0.5...2.0)
                    HStack { Text("Gentle"); Spacer(); Text("Aggressive") }
                        .font(.system(size: 10)).foregroundColor(Color(NSColor.secondaryLabelColor))
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Ambient Response Factor")
                        Spacer()
                        Text("\(settings.brightnessAmbientResponseFactor, specifier: "%.2f")×")
                            .monospacedDigit()
                    }
                    Slider(value: $settings.brightnessAmbientResponseFactor,
                           in: DMBBrightnessCurve.ambientResponseFactorRange,
                           step: 0.05)
                    HStack { Text("Darker room needed"); Spacer(); Text("Dims sooner") }
                        .font(.system(size: 10)).foregroundColor(Color(NSColor.secondaryLabelColor))
                    Text("Lower factors shift the same brightness levels into darker conditions.")
                        .font(.system(size: 10)).foregroundColor(Color(NSColor.tertiaryLabelColor))
                }
            }
            .disabled(!settings.isAdjustBrightnessBasedOnAmbientLightEnabled || !brightness.isAvailable)

            HStack(spacing: 5) {
                Text("Ambient: \(brightness.ambient, specifier: "%.0f")")
                Text("Target: \(brightness.targetBrightness * 100, specifier: "%.0f")%")
                Spacer()
                if let until = brightness.pausedUntil, until > Date() {
                    Text("Paused (manual adjustment)")
                    Button("Resume") { brightness.resume() }
                } else if settings.isAdjustBrightnessBasedOnAmbientLightEnabled {
                    Text(brightness.isAvailable ? "Active" : "Display unavailable")
                } else {
                    Text("Off")
                }
            }
            .font(.system(size: 11))
            .foregroundColor(Color(NSColor.secondaryLabelColor))

            BrightnessCurveGraph(threshold: settings.darknessThreshold,
                                 normal: settings.brightnessNormalLevel,
                                 minimum: settings.brightnessMinimumLevel,
                                 steepness: settings.brightnessCurveSteepness,
                                 ambientResponseFactor: settings.brightnessAmbientResponseFactor,
                                 ambient: brightness.smoothedAmbient)
                .frame(height: 184)

            Text("Turn off “Automatically adjust brightness” in System Settings to prevent competing adjustments.")
                .font(.system(size: 10))
                .foregroundColor(Color(NSColor.tertiaryLabelColor))

            Button("Reset brightness settings") { settings.resetBrightnessSettings() }
                .font(.system(size: 11))
        }
    }

    private func brightnessSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue * 100, specifier: "%.0f")%")
                    .monospacedDigit()
            }
            .font(.system(size: 12))
            Slider(value: value, in: range)
        }
    }

    private var brightnessMinimumRange: ClosedRange<Double> {
        let upperBound = min(0.8, settings.brightnessNormalLevel)
        return upperBound < 0.05 ? 0...max(0, upperBound) : 0.05...upperBound
    }
}

private struct SettingsScrollerOffset: NSViewRepresentable {
    final class Coordinator {
        weak var scrollView: NSScrollView?
        weak var scroller: NSScroller?
        var standardScrollerWidth: CGFloat?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1)) }

    func updateNSView(_ probe: NSView, context: Context) {
        let coordinator = context.coordinator
        DispatchQueue.main.async {
            var ancestor: NSView? = probe
            while let view = ancestor, !(view is NSScrollView) {
                ancestor = view.superview
            }
            guard let scrollView = ancestor as? NSScrollView else { return }
            scrollView.tile()

            guard let scroller = scrollView.verticalScroller else { return }
            if coordinator.scrollView !== scrollView || coordinator.scroller !== scroller {
                coordinator.scrollView = scrollView
                coordinator.scroller = scroller
                coordinator.standardScrollerWidth = scroller.frame.width
            }
            guard let standardWidth = coordinator.standardScrollerWidth else { return }

            guard let windowContentView = scrollView.window?.contentView else { return }
            let windowRight = scrollView.convert(NSPoint(x: windowContentView.bounds.maxX, y: 0),
                                                 from: windowContentView).x
            let superview = scroller.superview ?? scrollView
            let rightEdge = superview.convert(NSPoint(x: windowRight, y: 0), from: scrollView).x
            var frame = scroller.frame
            frame.size.width = standardWidth / 2
            frame.origin.x = rightEdge - frame.width
            guard abs(frame.minX - scroller.frame.minX) > 0.1 ||
                    abs(frame.width - scroller.frame.width) > 0.1 else { return }
            scroller.frame = frame
        }
    }

    static func dismantleNSView(_ probe: NSView, coordinator: Coordinator) {
        coordinator.scroller = nil
        coordinator.scrollView = nil
        coordinator.standardScrollerWidth = nil
    }

}

private struct BrightnessCurveGraph: View {
    let threshold: Double
    let normal: Double
    let minimum: Double
    let steepness: Double
    let ambientResponseFactor: Double
    let ambient: Double

    var body: some View {
        VStack(spacing: 7) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Brightness response")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Logarithmic ambient scale")
                        .font(.system(size: 10))
                        .foregroundColor(Color(NSColor.secondaryLabelColor))
                }
                Spacer()
                Text("\(normal * 100, specifier: "%.0f")% → \(minimum * 100, specifier: "%.0f")%")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
            }

            Canvas { context, size in
                let left: CGFloat = 34
                let right: CGFloat = 10
                let top: CGFloat = 7
                let bottom: CGFloat = 18
                let plot = CGRect(x: left, y: top, width: max(1, size.width - left - right), height: max(1, size.height - top - bottom))
                let xMin = max(threshold * 0.02, 0.001)
                let xMax = max(threshold * 4, xMin * 2)
                func x(_ value: Double) -> CGFloat {
                    let fraction = min(max((log(max(value, xMin)) - log(xMin)) / (log(xMax) - log(xMin)), 0), 1)
                    return plot.minX + CGFloat(fraction) * plot.width
                }
                func y(_ value: Double) -> CGFloat { plot.maxY - CGFloat(value) * plot.height }

                for (value, label) in [(1.0, "100%"), (0.5, "50%"), (0.0, "0%" )] {
                    let lineY = y(value)
                    var grid = Path()
                    grid.move(to: CGPoint(x: plot.minX, y: lineY))
                    grid.addLine(to: CGPoint(x: plot.maxX, y: lineY))
                    context.stroke(grid, with: .color(Color(NSColor.separatorColor).opacity(value == 0 ? 0.45 : 0.24)), lineWidth: 0.7)
                    context.draw(Text(label).font(.system(size: 8, weight: .medium)).foregroundColor(Color(NSColor.tertiaryLabelColor)),
                                 at: CGPoint(x: left - 6, y: lineY), anchor: .trailing)
                }

                for anchor in [threshold * 0.2 * ambientResponseFactor,
                               threshold,
                               threshold * 1.6 * ambientResponseFactor] where anchor > 0 {
                    var guide = Path()
                    guide.move(to: CGPoint(x: x(anchor), y: plot.minY))
                    guide.addLine(to: CGPoint(x: x(anchor), y: plot.maxY))
                    context.stroke(guide, with: .color(Color(NSColor.tertiaryLabelColor).opacity(0.5)),
                                   style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                }

                var curve = Path()
                for index in 0...100 {
                    let fraction = Double(index) / 100
                    let sample = exp(log(xMin) + fraction * (log(xMax) - log(xMin)))
                    let response = DMBBrightnessCurve.targetBrightness(ambient: sample, threshold: threshold,
                                                                        normal: normal, minimum: minimum, steepness: steepness,
                                                                        ambientResponseFactor: ambientResponseFactor)
                    let point = CGPoint(x: x(sample), y: y(response))
                    if index == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
                }

                var fill = curve
                fill.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
                fill.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
                fill.closeSubpath()
                context.fill(fill, with: .linearGradient(
                    Gradient(colors: [Color.accentColor.opacity(0.24), Color.accentColor.opacity(0.015)]),
                    startPoint: CGPoint(x: plot.minX, y: plot.minY),
                    endPoint: CGPoint(x: plot.minX, y: plot.maxY)
                ))
                context.stroke(curve, with: .color(Color.accentColor.opacity(0.16)), lineWidth: 7)
                context.stroke(curve, with: .linearGradient(
                    Gradient(colors: [Color.accentColor, Color.purple.opacity(0.9)]),
                    startPoint: CGPoint(x: plot.minX, y: plot.minY),
                    endPoint: CGPoint(x: plot.maxX, y: plot.minY)
                ), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))

                if ambient > 0 {
                    let response = DMBBrightnessCurve.targetBrightness(ambient: ambient, threshold: threshold,
                                                                        normal: normal, minimum: minimum, steepness: steepness,
                                                                        ambientResponseFactor: ambientResponseFactor)
                    let marker = CGPoint(x: x(ambient), y: y(response))
                    var markerGuide = Path()
                    markerGuide.move(to: marker)
                    markerGuide.addLine(to: CGPoint(x: marker.x, y: plot.maxY))
                    context.stroke(markerGuide, with: .color(Color.accentColor.opacity(0.55)),
                                   style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    context.fill(Path(ellipseIn: CGRect(x: marker.x - 9, y: marker.y - 9, width: 18, height: 18)),
                                 with: .color(Color.accentColor.opacity(0.16)))
                    context.fill(Path(ellipseIn: CGRect(x: marker.x - 5, y: marker.y - 5, width: 10, height: 10)),
                                 with: .color(Color(NSColor.windowBackgroundColor)))
                    context.fill(Path(ellipseIn: CGRect(x: marker.x - 3, y: marker.y - 3, width: 6, height: 6)),
                                 with: .color(Color.accentColor))
                }

                context.draw(Text("0.02×T").font(.system(size: 8, weight: .medium)).foregroundColor(Color(NSColor.tertiaryLabelColor)),
                             at: CGPoint(x: plot.minX, y: size.height - 4), anchor: .leading)
                context.draw(Text("T").font(.system(size: 8, weight: .medium)).foregroundColor(Color(NSColor.tertiaryLabelColor)),
                             at: CGPoint(x: x(max(threshold, xMin)), y: size.height - 4), anchor: .center)
                context.draw(Text("4×T").font(.system(size: 8, weight: .medium)).foregroundColor(Color(NSColor.tertiaryLabelColor)),
                             at: CGPoint(x: plot.maxX, y: size.height - 4), anchor: .trailing)
            }
            .frame(height: 112)
        }
        .padding(12)
        .background(
            LinearGradient(colors: [Color(NSColor.controlBackgroundColor), Color(NSColor.windowBackgroundColor).opacity(0.72)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(Color(NSColor.separatorColor).opacity(0.45), lineWidth: 0.7))
    }
}

extension NumberFormatter {
    static let noFractionDigits: NumberFormatter = {
        let f = NumberFormatter()
        
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        
        return f
    }()
}

extension Double {
    var formattedNoFractionDigits: String {
        NumberFormatter.noFractionDigits.string(from: NSNumber(value: self)) ?? "!!!"
    }
    var formattedTime: String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .positional
        return (formatter.string(from: self) ?? "!!!" ) + "s"
    }
    var formattedLongTime: String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        return formatter.string(from: self) ?? "!!!"
    }
}

extension DMBSettings {
    var currentSettingsDescription: String {
        guard isChangeSystemAppearanceBasedOnAmbientLightEnabled else {
            return "Dark Mode will not be enabled automatically based on ambient light."
        }
        
        return "Dark Mode will be enabled when the ambient light stays below \(darknessThreshold.formattedNoFractionDigits) for over \(darknessThresholdIntervalInSeconds.formattedLongTime)."
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
            .frame(maxWidth: 385)
            .environmentObject(DMBAmbientLightSensorReader(frequency: .realtime))
            .environmentObject(DMBSettings(forPreview: true))
            .environmentObject(DMBSunsetLocationProvider(settings: DMBSettings(forPreview: true)))
            .previewLayout(.sizeThatFits)
    }
}
