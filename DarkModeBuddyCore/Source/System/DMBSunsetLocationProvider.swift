import Cocoa
import CoreLocation
import Combine

public final class DMBSunsetLocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let settings: DMBSettings
    private let manager: CLLocationManager
    private var wakeObserver: NSObjectProtocol?
    private var shouldRequestLocationAfterAuthorization = false

    @Published public private(set) var authorizationStatus: CLAuthorizationStatus
    @Published public private(set) var lastError: String?

    public init(settings: DMBSettings) {
        self.settings = settings
        let manager = CLLocationManager()
        self.manager = manager
        self.authorizationStatus = manager.authorizationStatus
        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshIfAuthorized()
        }
    }

    deinit {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    public var hasLocationAccess: Bool {
        authorizationStatus == .authorized
    }

    public var locationDescription: String {
        if let location = settings.sunsetLocation {
            return String(format: "%.3f°, %.3f°", location.latitude, location.longitude)
        }

        if let lastError {
            return lastError
        }

        if authorizationStatus == .denied || authorizationStatus == .restricted {
            return "Location access is disabled in System Settings."
        }

        return hasLocationAccess ? "Finding current location…" : "Set current location to enable sunset locking."
    }

    public func requestCurrentLocation() {
        lastError = nil

        switch authorizationStatus {
        case .notDetermined:
            shouldRequestLocationAfterAuthorization = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            lastError = "Allow location access in System Settings to update this location."
        default:
            guard hasLocationAccess else { return }
            manager.requestLocation()
        }
    }

    public func refreshIfAuthorized() {
        guard settings.isDarkThemeLockedAfterSunset, hasLocationAccess else { return }
        manager.requestLocation()
    }

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if hasLocationAccess && (settings.isDarkThemeLockedAfterSunset || shouldRequestLocationAfterAuthorization) {
            shouldRequestLocationAfterAuthorization = false
            manager.requestLocation()
        }
    }

    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last,
              CLLocationCoordinate2DIsValid(location.coordinate) else { return }

        settings.sunsetLocation = DMBLocationCoordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        lastError = nil
    }

    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        lastError = "Couldn't get the current location. Try again."
    }
}

public enum DMBSunsetCalculator {
    private enum SolarDay {
        case normal(sunrise: Date, sunset: Date)
        case polarDay
        case polarNight
        case unavailable
    }

    public static func isAfterSunset(
        at date: Date = Date(),
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let startOfDay = calendar.startOfDay(for: date)

        switch solarDay(containing: startOfDay, latitude: latitude, longitude: longitude, timeZone: timeZone) {
        case .normal(let sunrise, let sunset):
            if date >= sunset { return true }
            guard date < sunrise,
                  let previousDay = calendar.date(byAdding: .day, value: -1, to: startOfDay) else { return false }
            switch solarDay(containing: previousDay, latitude: latitude, longitude: longitude, timeZone: timeZone) {
            case .normal(_, let previousSunset): return date >= previousSunset
            case .polarNight: return true
            case .polarDay, .unavailable: return false
            }
        case .polarNight:
            return true
        case .polarDay, .unavailable:
            return false
        }
    }

    public static func nextSunrise(
        after date: Date = Date(),
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> Date? {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var day = calendar.startOfDay(for: date)

        for _ in 0...370 {
            if case .normal(let sunrise, _) = solarDay(containing: day, latitude: latitude,
                                                       longitude: longitude, timeZone: timeZone), sunrise > date {
                return sunrise
            }
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = nextDay
        }
        return nil
    }

    private static func solarDay(
        containing date: Date,
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone
    ) -> SolarDay {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return .unavailable }

        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = timeZone
        let components = localCalendar.dateComponents([.year], from: date)
        guard let year = components.year,
              let dayOfYear = localCalendar.ordinality(of: .day, in: .year, for: date) else { return .unavailable }

        let sunrise = solarEvent(dayOfYear: dayOfYear, year: year, latitude: latitude,
                                 longitude: longitude, isSunrise: true)
        let sunset = solarEvent(dayOfYear: dayOfYear, year: year, latitude: latitude,
                                longitude: longitude, isSunrise: false)

        switch (sunrise, sunset) {
        case (.event(let sunrise), .event(let sunset)):
            return .normal(sunrise: sunrise, sunset: sunset)
        case (.polarNight, _), (_, .polarNight):
            return .polarNight
        case (.polarDay, _), (_, .polarDay):
            return .polarDay
        default:
            return .unavailable
        }
    }

    private enum SolarEvent {
        case event(Date)
        case polarDay
        case polarNight
        case unavailable
    }

    private static func solarEvent(
        dayOfYear: Int,
        year: Int,
        latitude: Double,
        longitude: Double,
        isSunrise: Bool
    ) -> SolarEvent {
        let longitudeHour = longitude / 15
        let approximateHour = isSunrise ? 6.0 : 18.0
        let approximateTime = Double(dayOfYear) + (approximateHour - longitudeHour) / 24
        let meanAnomaly = 0.9856 * approximateTime - 3.289
        let trueLongitude = normalizedDegrees(meanAnomaly + 1.916 * sin(radians(meanAnomaly))
                                              + 0.020 * sin(2 * radians(meanAnomaly)) + 282.634)
        var rightAscension = normalizedDegrees(atan(0.91764 * tan(radians(trueLongitude))) * 180 / .pi)
        rightAscension += floor(trueLongitude / 90) * 90 - floor(rightAscension / 90) * 90
        rightAscension /= 15

        let sinDeclination = 0.39782 * sin(radians(trueLongitude))
        let cosDeclination = cos(asin(sinDeclination))
        let cosHourAngle = (cos(radians(90.833)) - sinDeclination * sin(radians(latitude)))
            / (cosDeclination * cos(radians(latitude)))

        if cosHourAngle > 1 { return .polarNight }
        if cosHourAngle < -1 { return .polarDay }

        let hourAngleDegrees = acos(cosHourAngle) * 180 / .pi
        let hourAngle = (isSunrise ? 360 - hourAngleDegrees : hourAngleDegrees) / 15
        let localMeanTime = hourAngle + rightAscension - 0.06571 * approximateTime - 6.622
        let utcHours = normalizedHours(localMeanTime - longitudeHour)

        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var yearStart = DateComponents()
        yearStart.year = year
        yearStart.month = 1
        yearStart.day = 1
        guard let januaryFirst = utcCalendar.date(from: yearStart) else { return .unavailable }
        let eventDate = januaryFirst.addingTimeInterval(Double(dayOfYear - 1) * 86_400 + utcHours * 3_600)
        return .event(eventDate)
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }

    private static func normalizedDegrees(_ degrees: Double) -> Double {
        let value = degrees.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    private static func normalizedHours(_ hours: Double) -> Double {
        let value = hours.truncatingRemainder(dividingBy: 24)
        return value < 0 ? value + 24 : value
    }
}
