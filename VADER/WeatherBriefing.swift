import SwiftUI

struct WeatherBriefingPeriod: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
}

enum WeatherBriefingDetailLevel: String, CaseIterable, Identifiable, Equatable {
    case simple
    case detailed
    case expert

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simple: return "Enkelt"
        case .detailed: return "Detaljerat"
        case .expert: return "Expert"
        }
    }

    var explanation: String {
        switch self {
        case .simple: return "Kort sammanfattning med det viktigaste inför dagen."
        case .detailed: return "Sammanfattning, risker och utveckling under dagen."
        case .expert: return "Detaljerad analys med fler numeriska prognosvärden."
        }
    }
}

enum WeatherBriefingSource: Equatable {
    case hourly
    case daily
    case unavailable
}

struct WeatherBriefing: Equatable {
    let source: WeatherBriefingSource
    let headline: String
    let summary: String
    let recommendation: String
    let highlights: [String]
    let periods: [WeatherBriefingPeriod]
    let updatedAt: Date?
    let hasForecastData: Bool
}

enum WeatherBriefingDateFormat {
    private static func formatter(_ format: String) -> DateFormatter {
        let value = DateFormatter()
        value.locale = Locale(identifier: "sv_SE")
        value.timeZone = TimeZone(identifier: "Europe/Stockholm")
        value.dateFormat = format
        return value
    }

    static func time(_ date: Date) -> String {
        formatter("HH:mm").string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        formatter("d MMM yyyy 'kl.' HH:mm").string(from: date)
    }
}

enum WeatherBriefingTemperatureFormat {
    static func value(_ temperature: Int) -> String {
        if temperature > 0 { return "+\(temperature)" }
        if temperature < 0 { return "−\(temperature.magnitude)" }
        return "0"
    }

    static func range(low: Int, high: Int) -> String {
        "\(value(low)) till \(value(high)) °C"
    }
}


enum SMHIWarningDisplayState: Equatable {
    case active(level: String)
    case upcoming(summary: String, updated: String)
    case unavailable(lastSuccessfulUpdate: String)
    case none(lastUpdate: String)
    case unknown

    static func resolve(
        isActive: Bool,
        level: String,
        summary: String,
        updated: String
    ) -> SMHIWarningDisplayState {
        if summary.hasPrefix("Kunde inte uppdatera SMHI") {
            return .unavailable(lastSuccessfulUpdate: updated)
        }
        if isActive {
            return .active(level: level.isEmpty ? "nivå ej angiven" : level)
        }
        if summary.localizedCaseInsensitiveContains("Kommande:") {
            return .upcoming(summary: summary, updated: updated)
        }
        if summary.localizedCaseInsensitiveContains("Inga aktiva eller kommande") {
            return .none(lastUpdate: updated)
        }
        return .unknown
    }
}

enum WeatherBriefingEngine {
    static func make(
        weather: WeatherSnapshot,
        hours: [HourForecast],
        days: [DayForecast],
        updatedAt: Date?,
        now: Date = Date(),
        detailLevel: WeatherBriefingDetailLevel = .detailed
    ) -> WeatherBriefing {
        var swedishCalendar = Calendar(identifier: .gregorian)
        swedishCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let upcoming = hours.compactMap { hour -> (HourForecast, Date)? in
            guard let date = hour.date, date >= now,
                  swedishCalendar.isDate(date, inSameDayAs: now) else { return nil }
            return (hour, date)
        }.sorted { $0.1 < $1.1 }

        guard !upcoming.isEmpty else {
            if let day = days.first(where: { swedishCalendar.isDate($0.date, inSameDayAs: now) }) {
                return makeDailyFallback(weather: weather, day: day, updatedAt: updatedAt, detailLevel: detailLevel)
            }
            return WeatherBriefing(
                source: .unavailable,
                headline: "Dagens prognos saknas",
                summary: "Vädervakt har inte tillräckligt med timprognoser eller dagsprognos för att sammanfatta resten av dagen. Uppdatera vädret för att försöka hämta ett nytt underlag.",
                recommendation: "Kontrollera prognosen igen när nya väderdata finns tillgängliga.",
                highlights: [],
                periods: [],
                updatedAt: updatedAt,
                hasForecastData: false
            )
        }

        let forecastHours = upcoming.map { $0.0 }
        let low = forecastHours.map(\.temperature).min() ?? weather.temperature
        let high = forecastHours.map(\.temperature).max() ?? weather.temperature
        let strongestGust = forecastHours.map(\.gust).max() ?? weather.windGust
        let strongestWind = forecastHours.map(\.wind).max() ?? weather.wind
        // Keep the briefing aligned with the precipitation thresholds used by Vädervakten.
        let wetHours = upcoming.filter { WeatherWatchRules.isPrecipitationRisk($0.0) }
        let firstWet = wetHours.first
        let condition = weather.condition.trimmingCharacters(in: .whitespacesAndNewlines)
        let windRisk = WeatherWatchRules.isWindRisk(wind: strongestWind, gust: strongestGust)
        let frostRisk = upcoming.contains { hour, date in
            FrostRiskRules.isFrostRisk(temperature: hour.temperature, at: date)
        }
        let precipitationText: String
        if let firstWet {
            let time = WeatherBriefingDateFormat.time(firstWet.1)
            let kind = firstWet.0.condition.isEmpty ? "nederbörd" : firstWet.0.condition.lowercased()
            precipitationText = "Risk för \(kind) omkring kl. \(time)."
        } else {
            precipitationText = "Ingen tydlig nederbördssignal når Vädervakts risknivå i de tillgängliga timprognoserna."
        }

        let headline: String
        if windRisk {
            headline = "Blåsigt väder väntar."
        } else if frostRisk {
            headline = "Kyla och frost kan påverka dagen."
        } else if firstWet != nil {
            headline = "Nederbörd kan påverka dagen."
        } else {
            headline = condition.isEmpty ? "Så utvecklas vädret idag." : "En dag med \(condition.lowercased())."
        }

        var highlights = [
            "Temperaturen väntas ligga mellan \(WeatherBriefingTemperatureFormat.range(low: low, high: high)).",
            "Högsta prognostiserade vindby: \(Int(strongestGust.rounded())) m/s.",
            precipitationText
        ]
        if frostRisk { highlights.append("Minst en prognostimme ligger på eller under noll grader.") }
        if windRisk { highlights.append("Vind och byvind når Vädervakts nivå för vindbevakning.") }

        let recommendation: String
        if windRisk && frostRisk {
            recommendation = "Klä dig varmt och var extra uppmärksam på utsatta platser där vinden kan kännas kraftigare."
        } else if windRisk {
            recommendation = "Ta höjd för kraftiga vindbyar, särskilt på öppna och utsatta platser."
        } else if frostRisk {
            recommendation = "Var uppmärksam på frost och möjliga hala partier där fukt finns på vägbanan."
        } else if firstWet != nil {
            recommendation = "Planera med utrymme för nederbörden och kontrollera timprognosen innan du ger dig iväg."
        } else {
            recommendation = "Följ timprognosen om dina planer är väderkänsliga."
        }

        switch detailLevel {
        case .simple:
            let simpleRisks = [
                firstWet.map { "Risk för \($0.0.condition.isEmpty ? "nederbörd" : $0.0.condition.lowercased()) omkring kl. \(WeatherBriefingDateFormat.time($0.1))." },
                windRisk ? "Vindbyarna kan bli kraftiga." : nil,
                frostRisk ? "Frost kan förekomma under någon av prognostimmarna." : nil
            ].compactMap { $0 }
            highlights = [
                "Temperaturen blir ungefär \(WeatherBriefingTemperatureFormat.range(low: low, high: high)).",
                simpleRisks.isEmpty ? "Ingen tydlig nederbörds-, vind- eller frostrisk enligt tillgängliga prognosvärden." : simpleRisks.joined(separator: " ")
            ]
        case .detailed:
            break
        case .expert:
            let highestChance = forecastHours.map(\.precipitationChance).max() ?? 0
            let highestHourlyPrecipitation = forecastHours.map(\.precipitation).max() ?? 0
            let averageWind = forecastHours.isEmpty ? 0 : forecastHours.map(\.wind).reduce(0, +) / Double(forecastHours.count)
            highlights.append("Högsta nederbördssannolikhet: \(highestChance) %.")
            highlights.append("Största timvisa nederbördsmängd: \(String(format: "%.1f", highestHourlyPrecipitation)) mm.")
            highlights.append("Medelvind under tillgängliga timmar: \(String(format: "%.1f", averageWind)) m/s.")
        }

        let periods = detailLevel == .simple ? [] : makePeriods(from: upcoming)
        let summary: String
        switch detailLevel {
        case .simple:
            summary = "I \(weather.place) väntas \(WeatherBriefingTemperatureFormat.range(low: low, high: high)). \(firstWet == nil ? "Ingen tydlig nederbörd väntas." : precipitationText)"
        case .detailed, .expert:
            summary = "För \(weather.place) visar prognosen temperatur mellan \(WeatherBriefingTemperatureFormat.range(low: low, high: high)). \(precipitationText) Vindbyarna kan nå omkring \(Int(strongestGust.rounded())) m/s."
        }
        return WeatherBriefing(
            source: .hourly,
            headline: headline,
            summary: summary,
            recommendation: recommendation,
            highlights: highlights,
            periods: periods,
            updatedAt: updatedAt,
            hasForecastData: true
        )
    }
    
    private static func makeDailyFallback(
        weather: WeatherSnapshot,
        day: DayForecast,
        updatedAt: Date?,
        detailLevel: WeatherBriefingDetailLevel
    ) -> WeatherBriefing {
        let condition = day.condition.trimmingCharacters(in: .whitespacesAndNewlines)
        let windRisk = WeatherWatchRules.isWindRisk(wind: day.wind, gust: day.gust)
        let conditionLower = condition.lowercased()
        let precipitationRisk = WeatherWatchRules.isPrecipitationRisk(
            condition: condition,
            precipitationChance: day.precipitationChance,
            precipitation: day.precipitation
        )
        let precipitationText = precipitationRisk
            ? "Dagsprognosen visar nederbördssignal: \(conditionLower), \(day.precipitationChance) % sannolikhet och \(String(format: "%.1f", day.precipitation)) mm."
            : "Dagsprognosen visar ingen tydlig nederbördssignal på Vädervakts risknivå."
        let headline: String
        if windRisk {
            headline = "Blåsigt väder väntar."
        } else if precipitationRisk {
            headline = "Nederbörd kan påverka dagen."
        } else if condition.isEmpty {
            headline = "Så ser dagens väder ut."
        } else {
            headline = "En dag med \(conditionLower)."
        }
        let recommendation: String
        if windRisk {
            recommendation = "Ta höjd för vind och vindbyar, särskilt på öppna och utsatta platser."
        } else if precipitationRisk {
            recommendation = "Planera med utrymme för nederbörd och kontrollera prognosen igen innan du ger dig iväg."
        } else {
            recommendation = "Följ prognosen under dagen om dina planer är väderkänsliga."
        }
        var highlights = [
            "Dagens temperatur väntas ligga mellan \(WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)).",
            "Prognostiserade vindbyar: upp till \(Int(day.gust.rounded())) m/s.",
            precipitationText,
            "Översikten bygger på dagsprognosen; timvisa tidpunkter saknas."
        ]
        let summary: String
        switch detailLevel {
        case .simple:
            summary = "I \(weather.place) väntas \(WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)). \(precipitationRisk ? "Det finns risk för nederbörd." : "Ingen tydlig nederbördssignal väntas.")"
            highlights = [
                "Temperaturen blir ungefär \(WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)).",
                precipitationRisk ? "Det finns risk för nederbörd." : "Ingen tydlig nederbördssignal väntas.",
                windRisk ? "Det kan blåsa rejält." : "Ingen tydlig vindrisk enligt Vädervakts nivåer."
            ]
        case .detailed:
            summary = "Dagsprognosen för \(weather.place) visar \(WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)). \(precipitationText) Vindbyar kan nå omkring \(Int(day.gust.rounded())) m/s."
        case .expert:
            summary = "Dagsprognosen för \(weather.place) visar \(WeatherBriefingTemperatureFormat.range(low: day.low, high: day.high)). \(precipitationText) Vindbyar kan nå omkring \(Int(day.gust.rounded())) m/s."
            highlights.append("Nederbördssannolikhet: \(day.precipitationChance) %.")
            highlights.append("Prognostiserad nederbördsmängd: \(String(format: "%.1f", day.precipitation)) mm.")
            highlights.append("Prognostiserad medelvind: \(String(format: "%.1f", day.wind)) m/s.")
        }
        return WeatherBriefing(
            source: .daily,
            headline: headline,
            summary: summary,
            recommendation: recommendation,
            highlights: highlights,
            periods: [],
            updatedAt: updatedAt,
            hasForecastData: true
        )
    }

    private static func makePeriods(from values: [(HourForecast, Date)]) -> [WeatherBriefingPeriod] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm") ?? .current
        let groups: [(String, Range<Int>, String)] = [
            ("Natt", 0..<5, "moon.stars.fill"),
            ("Morgon", 5..<11, "sunrise.fill"),
            ("Mitt på dagen", 11..<16, "sun.max.fill"),
            ("Eftermiddag", 16..<19, "sun.haze.fill"),
            ("Kväll och natt", 19..<24, "moon.stars.fill")
        ]
        return groups.compactMap { group in
            let (title, hours, symbol) = group
            let matching = values.filter { hours.contains(calendar.component(.hour, from: $0.1)) }
            guard let first = matching.first?.0 else { return nil }
            let low = matching.map { $0.0.temperature }.min() ?? first.temperature
            let high = matching.map { $0.0.temperature }.max() ?? first.temperature
            let gust = matching.map { $0.0.gust }.max() ?? first.gust
            let wet = matching.contains { WeatherWatchRules.isPrecipitationRisk($0.0) }
            let detail = "Temperatur \(WeatherBriefingTemperatureFormat.range(low: low, high: high)). Vindbyar upp till \(Int(gust.rounded())) m/s. " + (wet ? "Nederbörd kan förekomma." : "Ingen tydlig nederbördssignal i de tillgängliga timmarna.")
            return WeatherBriefingPeriod(id: title, title: title, detail: detail, symbol: symbol)
        }
    }
}

struct WeatherBriefingCard: View {
    let weather: WeatherSnapshot
    let hours: [HourForecast]
    let days: [DayForecast]
    let updatedAt: Date?
    let openDetail: () -> Void
    @AppStorage("Regnvakt.briefing.detailLevel") private var storedDetailLevel = WeatherBriefingDetailLevel.detailed.rawValue

    private var briefing: WeatherBriefing {
        let level = WeatherBriefingDetailLevel(rawValue: storedDetailLevel) ?? .detailed
        return WeatherBriefingEngine.make(
            weather: weather,
            hours: hours,
            days: days,
            updatedAt: updatedAt,
            detailLevel: level
        )
    }

    var body: some View {
        Button(action: openDetail) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Label("DAGENS VÄDERBRIEFING", systemImage: "text.alignleft")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(Color.cyan)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                Text(briefing.headline)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                Text(briefing.summary)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                HStack(spacing: 7) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Color.orange)
                    Text(briefing.recommendation)
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .font(.system(size: 12, weight: .semibold))
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(red: 0.025, green: 0.16, blue: 0.25), Color(red: 0.015, green: 0.075, blue: 0.13)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 19, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Color.cyan.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dagens väderbriefing. \(briefing.headline) Öppna fördjupad briefing.")
    }
}

struct WeatherBriefingDetailView: View {
    let weather: WeatherSnapshot
    let hours: [HourForecast]
    let days: [DayForecast]
    let updatedAt: Date?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("Regnvakt.smhi.active") private var smhiWarningActive = false
    @AppStorage("Regnvakt.smhi.level") private var smhiWarningLevel = ""
    @AppStorage("Regnvakt.smhi.summary") private var smhiWarningSummary = ""
    @AppStorage("Regnvakt.smhi.updated") private var smhiWarningUpdated = ""
    @AppStorage("Regnvakt.briefing.detailLevel") private var storedDetailLevel = WeatherBriefingDetailLevel.detailed.rawValue

    private var detailLevel: WeatherBriefingDetailLevel {
        WeatherBriefingDetailLevel(rawValue: storedDetailLevel) ?? .detailed
    }

    private var briefing: WeatherBriefing {
        WeatherBriefingEngine.make(
            weather: weather,
            hours: hours,
            days: days,
            updatedAt: updatedAt,
            detailLevel: detailLevel
        )
    }

    private var periodExplanation: String {
        switch briefing.source {
        case .hourly:
            return "Det finns inte tillräckligt med timdata för att dela upp resten av dagen i tidsperioder."
        case .daily:
            return "Timprognosen saknas. Dagsprognosen ger en överblick, men innehåller inga tillförlitliga tidpunkter för dagens olika perioder."
        case .unavailable:
            return "Det finns inte tillräckligt med prognosdata för att beskriva dagens utveckling."
        }
    }

    private var sourceExplanation: String {
        switch briefing.source {
        case .hourly:
            return "Analysen bygger på tillgängliga timprognoser. Värden och tidpunkter kan ändras när prognosen uppdateras."
        case .daily:
            return "Timprognoser saknas. Sammanfattningen bygger därför på dagsprognosens temperatur-, nederbörds- och vindvärden. Inga timvisa tidpunkter har uppskattats."
        case .unavailable:
            return "Prognosunderlaget är otillräckligt. Ingen slutsats om dagens väder har dragits."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("VÄDERBRIEFING")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.3)
                            .foregroundStyle(Color.cyan)
                        Text(briefing.headline)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(briefing.summary)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.78))
                        Picker("Detaljnivå", selection: $storedDetailLevel) {
                            ForEach(WeatherBriefingDetailLevel.allCases) { level in
                                Text(level.title).tag(level.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text(detailLevel.explanation)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                        if let updatedAt {
                            Text("Prognosunderlag uppdaterat \(WeatherBriefingDateFormat.dateTime(updatedAt))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    section("DET HÄR BÖR DU VETA", symbol: "lightbulb.fill") {
                        Text(briefing.recommendation)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                        ForEach(briefing.highlights, id: \.self) { item in
                            Label(item, systemImage: "checkmark.circle")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                    section("DAGENS UTVECKLING", symbol: "clock") {
                        if briefing.periods.isEmpty {
                            Text(periodExplanation)
                                .foregroundStyle(.white.opacity(0.65))
                        } else {
                            ForEach(briefing.periods) { period in
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: period.symbol)
                                        .font(.system(size: 17))
                                        .foregroundStyle(Color.cyan)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(period.title)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(.white)
                                        Text(period.detail)
                                            .font(.system(size: 13))
                                            .foregroundStyle(.white.opacity(0.72))
                                    }
                                }
                            }
                        }
                    }
                    section("OFFICIELLA VÄDERVARNINGAR", symbol: "exclamationmark.triangle.fill") {
                        switch SMHIWarningDisplayState.resolve(
                            isActive: smhiWarningActive,
                            level: smhiWarningLevel,
                            summary: smhiWarningSummary,
                            updated: smhiWarningUpdated
                        ) {
                        case .unavailable(let lastSuccessfulUpdate):
                            VStack(alignment: .leading, spacing: 5) {
                                Text("SMHI-varningarna kunde inte hämtas. Varningsstatus är därför okänd – det går inte att bekräfta att det saknas aktiva varningar.")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.orange)
                                if !lastSuccessfulUpdate.isEmpty {
                                    Text("Senast lyckade hämtning: \(lastSuccessfulUpdate).")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.58))
                                }
                            }
                        case .active(let level):
                            Text("Aktiv SMHI-varning: \(level). Kontrollera varningens område och giltighetstid i varningsvyn.")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.orange)
                        case .upcoming(let summary, let updated):
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Ingen varning har börjat gälla ännu. SMHI har registrerat följande kommande varning: \(summary)")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.orange)
                                if !updated.isEmpty {
                                    Text("Hämtad: \(updated).")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.58))
                                }
                            }
                        case .none(let lastUpdate):
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Ingen aktiv eller kommande SMHI-varning finns i den senast hämtade informationen.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white.opacity(0.72))
                                if !lastUpdate.isEmpty {
                                    Text("Senast hämtad: \(lastUpdate).")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.58))
                                }
                            }
                        case .unknown:
                            Text("SMHI-statusen är ännu inte verifierad. Varningsinformation saknas eller väntar på en lyckad hämtning.")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    section("PROGNOSENS UNDERLAG", symbol: "chart.xyaxis.line") {
                        Text(sourceExplanation)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Text("Väderbriefingen är en sammanfattning av prognosdata och ersätter inte officiella SMHI-varningar.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                        .padding(.top, 4)
                }
                .padding(18)
            }
            .background(Color(red: 0.008, green: 0.025, blue: 0.055).ignoresSafeArea())
            .navigationTitle(weather.place)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Stäng") { dismiss() }
                        .foregroundStyle(Color.cyan)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func section<Content: View>(
        _ title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1)
                .foregroundStyle(Color.cyan)
            content()
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 1))
    }
}
