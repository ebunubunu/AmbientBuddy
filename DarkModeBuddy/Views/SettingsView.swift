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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding([.top, .bottom])
        .padding([.leading, .trailing], 22)
        .onAppear { reader.activate() }
    }
    
    private var settingsControls: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 22) {
            Toggle(
                "Launch at Login",
                isOn: $settings.isLaunchAtLoginEnabled
            )
            
            Toggle(
                "Change Theme Automatically",
                isOn: $settings.isChangeSystemAppearanceBasedOnAmbientLightEnabled
            )
            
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
                                 ambient: brightness.smoothedAmbient)
                .frame(height: 110)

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

private struct BrightnessCurveGraph: View {
    let threshold: Double
    let normal: Double
    let minimum: Double
    let steepness: Double
    let ambient: Double

    var body: some View {
        Canvas { context, size in
            let left: CGFloat = 26
            let right: CGFloat = 8
            let top: CGFloat = 8
            let bottom: CGFloat = 22
            let plot = CGRect(x: left, y: top, width: max(1, size.width - left - right), height: max(1, size.height - top - bottom))
            let xMin = max(threshold * 0.1, 0.001)
            let xMax = max(threshold * 3, xMin * 2)
            func x(_ value: Double) -> CGFloat {
                let fraction = min(max((log(max(value, xMin)) - log(xMin)) / (log(xMax) - log(xMin)), 0), 1)
                return plot.minX + CGFloat(fraction) * plot.width
            }
            func y(_ value: Double) -> CGFloat { plot.maxY - CGFloat(value) * plot.height }

            var curve = Path()
            for index in 0...80 {
                let fraction = Double(index) / 80
                let sample = exp(log(xMin) + fraction * (log(xMax) - log(xMin)))
                let value = DMBBrightnessCurve.targetBrightness(ambient: sample, threshold: threshold,
                                                                normal: normal, minimum: minimum, steepness: steepness)
                let point = CGPoint(x: x(sample), y: y(value))
                if index == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
            }
            context.stroke(curve, with: .color(Color.accentColor), lineWidth: 2)
            if ambient > 0 {
                let markerValue = DMBBrightnessCurve.targetBrightness(ambient: ambient, threshold: threshold,
                                                                      normal: normal, minimum: minimum, steepness: steepness)
                let marker = CGRect(x: x(ambient) - 4, y: y(markerValue) - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: marker), with: .color(Color.orange))
            }
            context.stroke(Path(CGRect(x: plot.minX, y: plot.minY, width: plot.width, height: plot.height)),
                           with: .color(Color(NSColor.separatorColor)), lineWidth: 0.5)
            context.draw(Text("Brightness").font(.system(size: 9)).foregroundColor(.secondary),
                         at: CGPoint(x: 12, y: plot.midY), anchor: .center)
            context.draw(Text("0.1×T").font(.system(size: 9)).foregroundColor(.secondary),
                         at: CGPoint(x: plot.minX, y: size.height - 7), anchor: .leading)
            context.draw(Text("3×T").font(.system(size: 9)).foregroundColor(.secondary),
                         at: CGPoint(x: plot.maxX, y: size.height - 7), anchor: .trailing)
        }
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
            .previewLayout(.sizeThatFits)
    }
}
