import SwiftUI
import CoreLocation
import UserNotifications

private enum WatchPalette {
    static let cyan = Color(red: 0.04, green: 0.78, blue: 0.98)
    static let muted = Color(red: 0.69, green: 0.78, blue: 0.88)
    static let panel = Color(red: 0.015, green: 0.075, blue: 0.13).opacity(0.94)
    static let line = Color(red: 0.18, green: 0.52, blue: 0.72).opacity(0.48)
}

private struct WatchItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let active: Bool
    let isEnabled: Bool
    let riskDetected: Bool
    let detail: String
    let level: String
    let tint: Color
}

struct VaktDashboard: View {
    @State private var selectedWatch: WatchItem?
    @AppStorage("Regnvakt.smhi.active") private var smhiActive = false
    @AppStorage("Regnvakt.smhi.summary") private var smhiSummary = "Hämtar officiella varningar från SMHI…"
    @AppStorage("Regnvakt.smhi.level") private var smhiLevel = ""
    @AppStorage("Regnvakt.smhi.updated") private var smhiUpdated = ""
    @AppStorage("Regnvakt.notifications.rain") private var rainEnabled = true
    @AppStorage("Regnvakt.notifications.snow") private var snowEnabled = true
    @AppStorage("Regnvakt.notifications.wind") private var windEnabled = true
    @AppStorage("Regnvakt.notifications.thunder") private var thunderEnabled = true
    @AppStorage("Regnvakt.notifications.frost") private var frostEnabled = true
    @AppStorage("Regnvakt.notifications.smhi") private var smhiNotificationsEnabled = true
    @AppStorage("Regnvakt.notifications.enabled") private var notificationsEnabled = true
    let weather: WeatherSnapshot
    let coordinate: CLLocationCoordinate2D?
    let days: [DayForecast]
    let hours: [HourForecast]
    let refreshSMHIWarnings: () -> Void

    private var nearTermHours: [HourForecast] {
        let now = Date()
        let horizon = WeatherWatchRules.forecastHorizon(from: now)
        return hours.filter { hour in
            guard let date = hour.date else { return false }
            return date >= now && date <= horizon
        }.sorted {
            ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture)
        }
    }

    private var watches: [WatchItem] {
        let upcoming = nearTermHours
        let assessment = WeatherRiskAssessment.evaluate(
            weather: weather,
            hours: hours,
            smhiActive: smhiActive,
            smhiLevel: smhiLevel
        )
        let rain = assessment.rain
        let snow = assessment.snow
        let thunder = assessment.thunder
        let maxGust = max(weather.windGust, upcoming.map(\.gust).max() ?? 0)
        let maxWind = max(weather.wind, upcoming.map(\.wind).max() ?? 0)
        let wind = assessment.wind
        let frostHour = assessment.forecastFrostHour
        let wetNearFreeze = assessment.wetNearFreezeHour
        var swedishCalendar = Calendar(identifier: .gregorian)
        swedishCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let currentHourOfDay = swedishCalendar.component(.hour, from: Date())
        let currentFrost = FrostRiskRules.isFrostRisk(temperature: weather.temperature, localHour: currentHourOfDay)
        let frost = assessment.frost
        let precipitationTitle = "NEDERBÖRDSVAKTEN"
        let anyPrecipitationWatchEnabled = rainEnabled || snowEnabled
        let enabledPrecipitationHours = upcoming.filter { hour in
            (rainEnabled && WeatherWatchRules.isRainRisk(hour)) ||
            (snowEnabled && WeatherWatchRules.isSnowRisk(hour))
        }
        let enabledPrecipitationRisk = !enabledPrecipitationHours.isEmpty
        let precipitationDetail = enabledPrecipitationHours.first.map { "\($0.condition) väntas kl. \($0.time)" }
            ?? (!anyPrecipitationWatchEnabled && (rain || snow)
                ? "Risk finns i prognosen, men både regn- och snöbevakningen är avstängda"
                : "Ingen aktiverad nederbördsrisk når aviseringsgränsen kommande timmar")
        return [
            WatchItem(id: "precipitation", title: precipitationTitle, subtitle: "Nederbörd · regn · snö · duggregn", symbol: snowEnabled && !rainEnabled ? "cloud.snow.fill" : "cloud.rain.fill", active: notificationsEnabled && enabledPrecipitationRisk, isEnabled: notificationsEnabled && anyPrecipitationWatchEnabled, riskDetected: enabledPrecipitationRisk || (!anyPrecipitationWatchEnabled && (rain || snow)), detail: precipitationDetail, level: !notificationsEnabled || !anyPrecipitationWatchEnabled ? ((rain || snow) ? "RISK FINNS · VAKT AV" : "AVSTÄNGD") : enabledPrecipitationRisk ? "RISK I PROGNOS" : "LUGNT", tint: WatchPalette.cyan),
            WatchItem(id: "thunder", title: "ÅSKVAKTEN", subtitle: "Åska · blixtar · åskrisk", symbol: "cloud.bolt.rain.fill", active: notificationsEnabled && thunder && thunderEnabled, isEnabled: notificationsEnabled && thunderEnabled, riskDetected: thunder, detail: thunder ? "Åska förekommer i prognosen" : "Ingen åska identifierad i prognosen", level: !notificationsEnabled || !thunderEnabled ? "AVSTÄNGD" : thunder ? "RISK I PROGNOS" : "LUGNT", tint: Color.orange),
            WatchItem(id: "wind", title: "VINDVAKTEN", subtitle: "Vindstyrka · hårda vindbyar", symbol: "wind", active: notificationsEnabled && wind && windEnabled, isEnabled: notificationsEnabled && windEnabled, riskDetected: wind, detail: String(format: "Vind upp till %.1f m/s • byvind %.1f m/s", maxWind, maxGust), level: !notificationsEnabled || !windEnabled ? "AVSTÄNGD" : wind ? "FÖRHÖJD VIND" : "LUGNT", tint: Color(red: 0.54, green: 0.72, blue: 1.0)),
            WatchItem(id: "frost", title: "FROSTVAKTEN", subtitle: "Frostbildning · temperatur · separat halkrisk", symbol: "thermometer.snowflake", active: notificationsEnabled && frost && frostEnabled, isEnabled: notificationsEnabled && frostEnabled, riskDetected: frost, detail: wetNearFreeze.map { "Fukt/nederbörd och cirka \($0.temperature)° omkring kl. \($0.time) – risk för halka" } ?? (currentFrost ? "Frostrisk just nu: cirka \(weather.temperature)°. Frost kan bildas även utan nederbörd." : frostHour.map { "Frostrisk: cirka \($0.temperature)° kl. \($0.time). Frost kan bildas även utan nederbörd." } ?? "Ingen tydlig frostrisk i timprognosen"), level: !notificationsEnabled || !frostEnabled ? "AVSTÄNGD" : wetNearFreeze != nil ? "HALKRISK" : frost ? "FROSTRISK" : "LUGNT", tint: Color.cyan),
            WatchItem(id: "official", title: "SMHI:S VÄDERVARNINGAR", subtitle: "Officiella varningar som berör vald plats", symbol: "exclamationmark.triangle.fill", active: notificationsEnabled && smhiActive && smhiNotificationsEnabled, isEnabled: notificationsEnabled && smhiNotificationsEnabled, riskDetected: smhiActive, detail: smhiSummary + (smhiUpdated.isEmpty ? "" : " • Uppdaterad " + smhiUpdated), level: !notificationsEnabled || !smhiNotificationsEnabled ? "AVSTÄNGD" : smhiActive ? (smhiLevel.isEmpty ? "AKTIV VARNING" : smhiLevel + " VARNING") : "INGEN AKTIV VARNING", tint: smhiSeverityTint)
        ]
    }

    // Show detected weather events even when their notification toggle is off.
    // Notification preference controls delivery, not whether the user can see the risk.
    private var activeWatches: [WatchItem] { watches.filter(\.riskDetected) }
    private var prioritizedActiveWatches: [WatchItem] {
        activeWatches.sorted { priority(for: $0) > priority(for: $1) }
    }
    private var riskWatches: [WatchItem] { watches.filter(\.riskDetected) }

    private func priority(for watch: WatchItem) -> Int {
        switch watch.id {
        case "official":
            if watch.level.localizedCaseInsensitiveContains("röd") { return 100 }
            if watch.level.localizedCaseInsensitiveContains("orange") { return 90 }
            return 80
        case "thunder": return 70
        case "wind": return 60
        case "frost": return 50
        case "precipitation": return 40
        default: return 0
        }
    }

    private func shortTitle(for watch: WatchItem) -> String {
        switch watch.id {
        case "official": return "SMHI"
        case "precipitation": return "Regn/snö"
        case "thunder": return "Åska"
        case "wind": return "Vind"
        case "frost": return "Frost"
        default: return watch.title
        }
    }

    private func weatherGuardIcon(_ watch: WatchItem, size: CGFloat) -> some View {
        Image(systemName: watch.symbol)
            .symbolRenderingMode(.palette)
            .foregroundStyle(watch.tint, .white.opacity(0.88))
            .font(.system(size: size, weight: .semibold))
            .shadow(color: watch.tint.opacity(0.42), radius: 5)
            .frame(width: size + 5, height: size + 5)
            .accessibilityHidden(true)
    }

    private var smhiSeverityTint: Color {
        let level = smhiLevel.lowercased()
        if level.contains("röd") || level.contains("red") {
            return Color(red: 0.96, green: 0.29, blue: 0.27)
        }
        if level.contains("orange") {
            return Color(red: 0.98, green: 0.56, blue: 0.20)
        }
        return Color(red: 0.96, green: 0.78, blue: 0.25)
    }
    private var enabledWatchCount: Int {
        guard notificationsEnabled else { return 0 }
        return [rainEnabled, snowEnabled, thunderEnabled, windEnabled, frostEnabled, smhiNotificationsEnabled]
            .filter { $0 }.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("VÄDERVAKTER").font(.system(size: 28, weight: .black, design: .rounded)).foregroundStyle(.white)
                        Text("BEVAKNING FÖR \(weather.place.uppercased())").font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(WatchPalette.muted)
                    }
                    Spacer()
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 29)).foregroundStyle(WatchPalette.cyan)
                }
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(riskWatches.isEmpty ? "Inga förhöjda risker i prognosen" : "Risker i prognosen")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        Text("Väderläge för \(weather.place)")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(riskWatches.count) \(riskWatches.count == 1 ? "risk" : "risker")")
                            .font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(riskWatches.isEmpty ? WatchPalette.muted : WatchPalette.cyan)
                        Text("\(enabledWatchCount) BEVAKNINGAR PÅ")
                            .font(.system(size: 10, weight: .heavy)).tracking(0.6).foregroundStyle(WatchPalette.muted)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 13)
                .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(WatchPalette.line, lineWidth: 1))

                if !activeWatches.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AKTIVA VÄDERHÄNDELSER")
                            .font(.system(size: 10, weight: .heavy)).tracking(0.9)
                            .foregroundStyle(WatchPalette.muted)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 7)], alignment: .leading, spacing: 7) {
                            ForEach(prioritizedActiveWatches) { watch in
                                HStack(spacing: 6) {
                                    weatherGuardIcon(watch, size: 23)
                                    Text(shortTitle(for: watch))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9).padding(.vertical, 7)
                                .background(WatchPalette.cyan.opacity(0.09), in: Capsule())
                                .overlay(Capsule().stroke(watch.tint.opacity(0.42), lineWidth: 1))
                            }
                        }
                    }
                    .padding(12)
                    .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(WatchPalette.line, lineWidth: 1))
                }

                ForEach(watches) { watch in
                    watchCard(watch)
                }

                VStack(alignment: .leading, spacing: 9) {
                    Text("SÅ TOLKAR DU STATUSEN")
                        .font(.system(size: 11, weight: .heavy)).tracking(0.9)
                        .foregroundStyle(WatchPalette.muted)
                    statusLegendRow(color: Color(red: 0.24, green: 0.66, blue: 0.43), title: "Grön", detail: "Bevakningen är på")
                    statusLegendRow(color: Color(red: 0.98, green: 0.60, blue: 0.22), title: "Orange", detail: "Risk upptäckt i prognosen")
                    statusLegendRow(color: Color(red: 0.96, green: 0.29, blue: 0.27), title: "Röd", detail: "Officiell röd SMHI-varning")
                    statusLegendRow(color: WatchPalette.muted.opacity(0.55), title: "Grå", detail: "Bevakningen är avstängd")
                    Text("En bevakning kan vara på även när prognosen är lugn. Risk visas separat.")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
                .padding(13)
                .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(WatchPalette.line, lineWidth: 1))
                Text("PROGNOS: OPEN-METEO  •  VARNINGAR: SMHI").font(.system(size: 14, weight: .bold)).tracking(0.7).foregroundStyle(WatchPalette.muted.opacity(0.7)).frame(maxWidth: .infinity).padding(.top, 3).padding(.bottom, 20)
            }
            .padding(.horizontal, 14).padding(.top, 22)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $selectedWatch) { watch in
            WatchDetailSheet(watch: watch, coordinate: coordinate, hours: hours, refreshSMHIWarnings: refreshSMHIWarnings)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(red: 0.008, green: 0.025, blue: 0.055))
                .preferredColorScheme(.dark)
        }
    }

    private func statusPill(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).foregroundStyle(color)
        }
        .font(.system(size: 10, weight: .heavy))
        .tracking(0.45)
    }

    private func statusLegendRow(color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 48, alignment: .leading)
            Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private func watchCard(_ watch: WatchItem) -> some View {
        let activeGreen = Color(red: 0.24, green: 0.66, blue: 0.43)
        let riskOrange = Color(red: 0.98, green: 0.60, blue: 0.22)
        let disabledGray = WatchPalette.muted.opacity(0.55)
        let hasActiveSMHIWarning = watch.id == "official" && watch.riskDetected
        let isRedSMHIWarning = hasActiveSMHIWarning && (smhiLevel.localizedCaseInsensitiveContains("röd") || smhiLevel.localizedCaseInsensitiveContains("red"))
        let riskTint = isRedSMHIWarning ? Color(red: 0.96, green: 0.29, blue: 0.27) : (hasActiveSMHIWarning ? watch.tint : riskOrange)

        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 15)
                    .fill(LinearGradient(
                        colors: [watch.tint.opacity(0.18), WatchPalette.cyan.opacity(0.045)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(watch.tint.opacity(0.25), lineWidth: 1))
                if watch.id == "official" {
                    VStack(spacing: 1) {
                        weatherGuardIcon(watch, size: 31)
                            .foregroundStyle(watch.riskDetected ? watch.tint : WatchPalette.cyan)
                        Text("SMHI")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("SMHI:s officiella vädervarningar")
                } else {
                    weatherGuardIcon(watch, size: 35)
                        .opacity(watch.isEnabled ? 1 : 0.58)
                }
            }
            .frame(width: 76, height: 82)

            VStack(alignment: .leading, spacing: 5) {
                Text(watch.title).font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                Text(watch.subtitle).font(.system(size: 14, weight: .medium)).foregroundStyle(WatchPalette.muted).lineLimit(2)
                Text(watch.detail).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.88)).lineLimit(2)
                HStack(spacing: 10) {
                    statusPill(color: watch.isEnabled ? activeGreen : disabledGray,
                               title: watch.isEnabled ? "BEVAKNING PÅ" : "AVSTÄNGD")
                    if watch.riskDetected {
                        statusPill(color: riskTint, title: watch.level)
                    } else if watch.isEnabled {
                        Text("INGEN RISK JUST NU")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WatchPalette.muted)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(WatchPalette.muted.opacity(0.65))
                .padding(.leading, 2)
        }
        .padding(11)
        .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(watch.riskDetected ? riskTint.opacity(0.42) : WatchPalette.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
        .contentShape(RoundedRectangle(cornerRadius: 19))
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.22)) {
                selectedWatch = watch
            }
        }
        .animation(.easeInOut(duration: 0.28), value: watch.riskDetected)
        .animation(.easeInOut(duration: 0.28), value: watch.isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct WatchDetailSheet: View {
    let watch: WatchItem
    let coordinate: CLLocationCoordinate2D?
    let hours: [HourForecast]
    let refreshSMHIWarnings: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var notificationStatus = "Kontrollerar schemalagda aviseringar…"
    @State private var testStatus = ""
    @State private var smhiWarnings: [SMHIWarning] = []
    @State private var smhiWarningsLoading = false
    @State private var smhiWarningsError: String?
    @State private var smhiWarningsLoadGeneration = UUID()
    @AppStorage("Regnvakt.notifications.rain") private var rainEnabled = true
    @AppStorage("Regnvakt.notifications.snow") private var snowEnabled = true
    @AppStorage("Regnvakt.notifications.wind") private var windEnabled = true
    @AppStorage("Regnvakt.notifications.thunder") private var thunderEnabled = true
    @AppStorage("Regnvakt.notifications.frost") private var frostEnabled = true
    @AppStorage("Regnvakt.notifications.smhi") private var smhiEnabled = true
    @AppStorage("Regnvakt.notifications.enabled") private var notificationsEnabled = true
    @AppStorage("Regnvakt.smhi.summary") private var smhiSummary = "Ingen aktuell sammanfattning från SMHI."
    @AppStorage("Regnvakt.smhi.level") private var smhiLevel = ""
    @AppStorage("Regnvakt.smhi.updated") private var smhiUpdated = ""

    private var isWatchEnabled: Bool {
        guard notificationsEnabled else { return false }
        switch watch.id {
        case "precipitation": return rainEnabled || snowEnabled
        case "thunder": return thunderEnabled
        case "wind": return windEnabled
        case "frost": return frostEnabled
        case "official": return smhiEnabled
        default: return false
        }
    }

    private var displayedLevel: String {
        guard isWatchEnabled else { return "AVSTÄNGD" }
        if watch.id == "precipitation" {
            return relevantHours.isEmpty ? "LUGNT" : "RISK I PROGNOS"
        }
        return watch.level
    }
    private var displayedDetail: String {
        if !notificationsEnabled { return "Aviseringar är avstängda globalt i Regnvakt." }
        guard isWatchEnabled else { return "Bevakningen är avstängd. Inga aviseringar skickas från den här vakten." }
        if watch.id == "precipitation" {
            if let next = relevantHours.first {
                return "\(next.condition) väntas kl. \(next.time). Händelsen matchar en aktiverad nederbördsbevakning."
            }
            return "Ingen regn- eller snöhändelse når aviseringsgränsen för de nederbördsbevakningar som är aktiverade."
        }
        return watch.detail
    }

    private var nearTermHours: [HourForecast] {
        let now = Date()
        let horizon = WeatherWatchRules.notificationForecastHorizon(from: now)
        return hours.filter { hour in
            guard let date = hour.date else { return false }
            return date >= now && date <= horizon
        }.sorted {
            ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture)
        }
    }

    private func metricText(for hour: HourForecast) -> String {
        switch watch.id {
        case "precipitation":
            return "\(hour.precipitationChance)% · \(String(format: "%.1f", hour.precipitation)) mm"
        case "wind":
            return "Vind \(String(format: "%.1f", hour.wind)) · byar \(String(format: "%.1f", hour.gust)) m/s"
        case "frost":
            return isIceRisk(hour) ? "Halkrisk · \(String(format: "%.1f", hour.precipitation)) mm nederbörd"
                : "Frostrisk · \(String(format: "%.1f", hour.precipitation)) mm nederbörd"
        case "thunder":
            return hour.precipitation > 0
                ? "\(hour.precipitationChance)% · \(String(format: "%.1f", hour.precipitation)) mm"
                : "Åska i prognosen"
        default:
            return hour.condition
        }
    }

    private var firstRelevantTime: String? {
        relevantHours.first?.time
    }

    private func isIceRisk(_ hour: HourForecast, index: Int? = nil) -> Bool {
        let ordered = nearTermHours
        guard let index = index ?? ordered.firstIndex(where: { $0.id == hour.id }) else { return false }
        let condition = hour.condition.lowercased()
        let freezingPrecipitation = condition.contains("underkylt")
        let wetCondition = condition.contains("regn") || condition.contains("dugg") ||
            condition.contains("skur") || condition.contains("snö") || freezingPrecipitation
        let wetNow = hour.precipitation >= 0.2 ||
            (hour.precipitationChance >= 50 && wetCondition)
        let currentDate = hour.date
        let recentWet = ordered.prefix(index).reversed().contains { previous in
            guard let previousDate = previous.date, let currentDate else { return false }
            let elapsed = currentDate.timeIntervalSince(previousDate)
            guard elapsed > 0, elapsed <= 3 * 60 * 60 else { return false }
            let previousCondition = previous.condition.lowercased()
            let previousWetCondition = previousCondition.contains("regn") || previousCondition.contains("dugg") ||
                previousCondition.contains("skur") || previousCondition.contains("snö") ||
                previousCondition.contains("underkylt")
            return previous.precipitation >= 0.2 ||
                (previous.precipitationChance >= 50 && previousWetCondition)
        }
        return FrostRiskRules.isWetNearFreeze(
            temperature: hour.temperature,
            hasRecentWetWeather: wetNow || recentWet,
            freezingPrecipitation: freezingPrecipitation
        )
    }

    private var relevantHours: [HourForecast] {
        // This section is an alert-candidate view, not a generic weather forecast:
        // never show candidates for a watch that is globally or individually disabled.
        guard isWatchEnabled else { return [] }
        if watch.id == "frost" {
            // Frost and ice are separate scheduled event types but belong in the same
            // safety detail view. Keep the date-aware frost threshold and mirror the
            // scheduler's recent-wet-weather window for ice risk.
            return nearTermHours.enumerated().compactMap { index, hour in
                guard let date = hour.date else { return nil }
                let frost = FrostRiskRules.isFrostRisk(temperature: hour.temperature, at: date)
                return (frost || isIceRisk(hour, index: index)) ? hour : nil
            }
        }
        if watch.id == "precipitation" {
            return nearTermHours.filter { hour in
                (rainEnabled && WeatherWatchRules.isRainRisk(hour)) ||
                (snowEnabled && WeatherWatchRules.isSnowRisk(hour))
            }
        }
        if watch.id == "wind" { return nearTermHours.filter { WeatherWatchRules.isWindRisk($0) } }
        if watch.id == "thunder" { return nearTermHours.filter { $0.condition.localizedCaseInsensitiveContains("åska") } }
        // SMHI warnings are event data, not hourly precipitation forecast rows.
        if watch.id == "official" { return [] }
        return nearTermHours.filter {
            let c = $0.condition.lowercased()
            return c.contains("regn") || c.contains("snö") || c.contains("dugg") || c.contains("skur")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: watch.symbol).font(.system(size: 30, weight: .medium))
                            .foregroundStyle(watch.tint).frame(width: 62, height: 62)
                            .background(watch.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(watch.title).font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                            Text(displayedLevel).font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(watch.tint)
                        }
                        Spacer()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("BEVAKNING").font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(WatchPalette.cyan)
                        watchEnableControl
                    }
                    .padding(13).background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                    Text(displayedDetail).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                    if watch.id == "official" {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("SMHI:S OFFICIELLA VARNING")
                                .font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(WatchPalette.cyan)
                            HStack {
                                Text(smhiLevel.isEmpty ? (watch.riskDetected ? "Aktiv varning" : "Ingen aktiv varning") : smhiLevel)
                                    .font(.system(size: 17, weight: .bold)).foregroundStyle(watch.tint)
                                Spacer()
                                if watch.riskDetected {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(watch.tint)
                                }
                            }
                            Text(smhiSummary)
                                .font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                                .fixedSize(horizontal: false, vertical: true)
                            if smhiWarningsLoading {
                                ProgressView("Hämtar varningar från SMHI…").tint(WatchPalette.cyan)
                                    .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                            } else if let smhiWarningsError {
                                Text(smhiWarningsError).font(.system(size: 12, weight: .medium)).foregroundStyle(.orange)
                            } else if smhiWarnings.isEmpty {
                                Text("Inga aktiva eller kommande SMHI-varningar för den här platsen.")
                                    .font(.system(size: 13, weight: .medium)).foregroundStyle(WatchPalette.muted)
                            } else {
                                ForEach(smhiWarnings) { warning in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text(warning.level.uppercased()).font(.system(size: 11, weight: .heavy)).tracking(0.7).foregroundStyle(warning.color)
                                            Spacer()
                                            Text(SMHIWarningNotificationPolicy.parseDate(warning.start).map { $0 > Date() ? "KOMMANDE" : "AKTIV" } ?? "VARNING")
                                                .font(.system(size: 10, weight: .heavy)).foregroundStyle(WatchPalette.muted)
                                        }
                                        Text(warning.title).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                                        Text(warning.area).font(.system(size: 12, weight: .semibold)).foregroundStyle(WatchPalette.cyan)
                                        if !warning.description.isEmpty {
                                            Text(warning.description).font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                                        }
                                        if !warning.advice.isEmpty {
                                            Text("RÅD: " + warning.advice).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                                        }
                                        Text("Gäller: \(warning.start)" + (warning.end.isEmpty ? "" : " – \(warning.end)"))
                                            .font(.system(size: 10, weight: .medium)).foregroundStyle(WatchPalette.muted)
                                    }
                                    .padding(.vertical, 8)
                                    Divider().overlay(WatchPalette.line)
                                }
                            }
                            if !smhiUpdated.isEmpty {
                                Text("Senast uppdaterad: " + smhiUpdated)
                                    .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                            }
                            Button {
                                refreshSMHIWarnings()
                                Task { await loadSMHIWarnings() }
                            } label: {
                                Label("Uppdatera SMHI-varningar", systemImage: "arrow.clockwise")
                                    .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity).padding(11)
                                    .background(WatchPalette.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(WatchPalette.cyan)
                            }.buttonStyle(.plain)
                        }
                        .padding(13).background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                    } else {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("KOMMANDE AVISERINGSUNDERLAG · 24 H").font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(WatchPalette.cyan)
                             Text("Det här är riskhändelser i prognosen – inte en lista över redan schemalagda notiser. Se väntande iOS-notiser nedan.")
                                 .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                                 .fixedSize(horizontal: false, vertical: true)
                            if relevantHours.isEmpty {
                                Text(isWatchEnabled
                                    ? "Inga relevanta händelser hittades i den hämtade timprognosen."
                                    : "Bevakningen är avstängd. Inga aviseringskandidater visas.")
                                    .font(.system(size: 15)).foregroundStyle(WatchPalette.muted)
                            } else {
                                if let firstRelevantTime {
                                    Text("Första relevanta prognospunkt: kl. " + firstRelevantTime)
                                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(WatchPalette.muted)
                                        .padding(.bottom, 2)
                                }
                                ForEach(relevantHours.prefix(12)) { hour in
                                    HStack(alignment: .center, spacing: 8) {
                                        Text(hour.time).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                            .frame(width: 48, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(hour.condition).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text(metricText(for: hour)).font(.system(size: 11, weight: .medium)).foregroundStyle(WatchPalette.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 4)
                                        Text("\(hour.temperature)°").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white)
                                    }
                                    .padding(.vertical, 5)
                                    Divider().overlay(WatchPalette.line)
                                }
                                if relevantHours.count > 12 {
                                    Text("+ \(relevantHours.count - 12) ytterligare prognospunkter")
                                        .font(.system(size: 11, weight: .medium)).foregroundStyle(WatchPalette.muted)
                                }
                            }
                        }
                        .padding(13).background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("LOKALA AVISERINGAR").font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(WatchPalette.cyan)
                        Text(notificationStatus).font(.system(size: 14, weight: .medium)).foregroundStyle(WatchPalette.muted)
                        Button(action: sendTestNotification) {
                            Label("Skicka testavisering om 5 sekunder", systemImage: "bell.badge")
                                .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity).padding(12)
                                .background(WatchPalette.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(WatchPalette.cyan)
                        }.buttonStyle(.plain)
                        if !testStatus.isEmpty { Text(testStatus).font(.system(size: 16)).foregroundStyle(WatchPalette.muted) }
                        Text("Antalet visar väntande notiser i iOS, inte en garanti för att de visas vid exakt tid. Fokus och iOS-inställningar kan påverka leveransen.")
                            .font(.system(size: 16)).foregroundStyle(WatchPalette.muted.opacity(0.85))
                    }
                    .padding(13).background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 15))
                }.padding(16)
            }
            .navigationTitle("Bevakningsdetaljer").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Stäng") { dismiss() }.foregroundStyle(WatchPalette.cyan) } }
            .task {
                await loadPendingNotifications()
                if watch.id == "official" { await loadSMHIWarnings() }
            }
        }
    }

    @ViewBuilder private var watchEnableControl: some View {
        switch watch.id {
        case "precipitation":
            VStack(spacing: 10) {
                Toggle("Regnvakten", isOn: $rainEnabled).tint(WatchPalette.cyan)
                Toggle("Snövakten", isOn: $snowEnabled).tint(WatchPalette.cyan)
            }
            .onChange(of: rainEnabled) { _, _ in WeatherNotificationScheduler.refreshFromStoredForecast() }
            .onChange(of: snowEnabled) { _, _ in WeatherNotificationScheduler.refreshFromStoredForecast() }
        case "thunder":
            Toggle("Aktivera Åskvakten", isOn: $thunderEnabled).tint(WatchPalette.cyan)
                .onChange(of: thunderEnabled) { _, _ in WeatherNotificationScheduler.refreshFromStoredForecast() }
        case "wind":
            Toggle("Aktivera Vindvakten", isOn: $windEnabled).tint(WatchPalette.cyan)
                .onChange(of: windEnabled) { _, _ in WeatherNotificationScheduler.refreshFromStoredForecast() }
        case "frost":
            Toggle("Aktivera Frostvakten", isOn: $frostEnabled).tint(WatchPalette.cyan)
                .onChange(of: frostEnabled) { _, _ in WeatherNotificationScheduler.refreshFromStoredForecast() }
        case "official":
            Toggle("Aktivera SMHI-varningar", isOn: $smhiEnabled).tint(WatchPalette.cyan)
                .onChange(of: smhiEnabled) { _, enabled in
                    if !enabled {
                        SMHIWarningService.clearPendingNotifications()
                    } else {
                        SMHIWarningService.notificationsReenabled()
                        refreshSMHIWarnings()
                    }
                }
        default:
            Text("Ingen separat inställning finns för den här bevakningen.")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(WatchPalette.muted)
        }
    }

    @MainActor private func loadSMHIWarnings() async {
        guard watch.id == "official" else { return }
        let generation = UUID()
        smhiWarningsLoadGeneration = generation
        guard let coordinate else {
            smhiWarnings = []
            smhiWarningsError = "Väntar på en giltig position för att hämta lokala SMHI-varningar."
            smhiWarningsLoading = false
            return
        }
        smhiWarningsLoading = true
        smhiWarningsError = nil
        do {
            let fetched = try await SMHIWarningService.warnings(at: coordinate)
            // A slower earlier request must never overwrite a newer manual refresh.
            guard smhiWarningsLoadGeneration == generation else { return }
            smhiWarnings = fetched
            smhiWarningsError = nil
        } catch {
            guard smhiWarningsLoadGeneration == generation else { return }
            smhiWarningsError = "Kunde inte hämta SMHI-varningar. Kontrollera anslutningen och försök igen."
        }
        guard smhiWarningsLoadGeneration == generation else { return }
        smhiWarningsLoading = false
    }

    @MainActor private func loadPendingNotifications() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional || settings.authorizationStatus == .ephemeral
        guard allowed else { notificationStatus = "Notisbehörighet saknas eller är avstängd i iPhone."; return }
        let pending = await center.pendingNotificationRequests()
        let matching = pending.filter { request in
            if watch.id == "frost" {
                return request.identifier.hasPrefix("regnvakt.weather.frost.") || request.identifier.hasPrefix("regnvakt.weather.ice.")
            }
            if watch.id == "precipitation" {
                return request.identifier.hasPrefix("regnvakt.weather.rain.") || request.identifier.hasPrefix("regnvakt.weather.snow.")
            }
            if watch.id == "official" {
                return request.identifier.hasPrefix("smhi.")
            }
            return request.identifier.hasPrefix("regnvakt.weather.\(watch.id).")
        }
        notificationStatus = matching.isEmpty ? "Inga väntande aviseringar för den här vakten just nu." : "\(matching.count) väntande avisering(ar) i iOS."
    }

    private func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Vädervakten – test av \(watch.title.lowercased())"
        content.body = "Testavisering. iPhones lokala notiskanal fungerar."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: "regnvakt.test.\(watch.id).\(UUID().uuidString)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            DispatchQueue.main.async {
                testStatus = error == nil ? "Testavisering schemalagd. Den ska visas om cirka 5 sekunder." : "Kunde inte schemalägga testaviseringen: \(error!.localizedDescription)"
            }
        }
    }
}

struct ActiveWatchSummary: View {
    let weather: WeatherSnapshot
    let days: [DayForecast]
    let hours: [HourForecast]
    @AppStorage("Regnvakt.smhi.active") private var smhiActive = false
    @AppStorage("Regnvakt.smhi.level") private var smhiLevel = ""
    @AppStorage("Regnvakt.notifications.rain") private var rainEnabled = true
    @AppStorage("Regnvakt.notifications.snow") private var snowEnabled = true
    @AppStorage("Regnvakt.notifications.wind") private var windEnabled = true
    @AppStorage("Regnvakt.notifications.thunder") private var thunderEnabled = true
    @AppStorage("Regnvakt.notifications.frost") private var frostEnabled = true
    @AppStorage("Regnvakt.notifications.smhi") private var smhiEnabled = true
    @AppStorage("Regnvakt.notifications.enabled") private var notificationsEnabled = true

    private var activeTitles: [(String, String, Bool)] {
        let assessment = WeatherRiskAssessment.evaluate(
            weather: weather,
            hours: hours,
            smhiActive: smhiActive,
            smhiLevel: smhiLevel
        )
        var result: [(String, String, Bool)] = []
        if assessment.snow { result.append(("SNÖVAKTEN", "cloud.snow.fill", notificationsEnabled && snowEnabled)) }
        if assessment.rain { result.append(("REGNVAKTEN", "cloud.rain.fill", notificationsEnabled && rainEnabled)) }
        if assessment.thunder { result.append(("ÅSKVAKTEN", "cloud.bolt.rain.fill", notificationsEnabled && thunderEnabled)) }
        if assessment.wind { result.append(("VINDVAKTEN", "wind", notificationsEnabled && windEnabled)) }
        if assessment.frost { result.append(("FROSTVAKTEN", "thermometer.snowflake", notificationsEnabled && frostEnabled)) }
        if assessment.hasOfficialWarning { result.append(("SMHI-VARNING", "exclamationmark.triangle.fill", notificationsEnabled && smhiEnabled)) }
        return result
    }

    private var enabledCount: Int {
        guard notificationsEnabled else { return 0 }
        return [rainEnabled, snowEnabled, thunderEnabled, windEnabled, frostEnabled, smhiEnabled].filter { $0 }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("VÄDERVAKTER", systemImage: "shield.lefthalf.filled")
                    .font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(activeTitles.count) \(activeTitles.count == 1 ? "risk" : "risker")")
                        .font(.system(size: 13, weight: .heavy)).foregroundStyle(WatchPalette.cyan)
                    Text("\(enabledCount) BEVAKNINGAR PÅ")
                        .font(.system(size: 9, weight: .heavy)).tracking(0.5).foregroundStyle(WatchPalette.muted)
                }
            }
            if activeTitles.isEmpty {
                Text("Inga aktiverade vädervakter visar förhöjd risk just nu.")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(WatchPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 7) {
                    ForEach(Array(activeTitles.enumerated()), id: \.offset) { _, item in
                        let activeGreen = Color(red: 0.24, green: 0.66, blue: 0.43)
                        HStack(spacing: 6) {
                            Image(systemName: item.1).foregroundStyle(item.2 ? activeGreen : WatchPalette.muted)
                            Text(item.0).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.78)
                            Spacer(minLength: 0)
                            Circle().fill(item.2 ? activeGreen : WatchPalette.muted.opacity(0.55)).frame(width: 5, height: 5)
                            Text(item.2 ? "PÅ" : "AV")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(item.2 ? activeGreen : WatchPalette.muted)
                        }
                        .font(.system(size: 11, weight: .heavy))
                        .padding(.horizontal, 9).padding(.vertical, 9)
                        .background(item.2 ? Color(red: 0.025, green: 0.105, blue: 0.075) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(item.2 ? activeGreen.opacity(0.34) : WatchPalette.line, lineWidth: 1))
                    }
                }
            }
        }
        .padding(12)
        .background(WatchPalette.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(WatchPalette.line, lineWidth: 1))
    }
}
