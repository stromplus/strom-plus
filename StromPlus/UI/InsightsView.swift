import SwiftUI
import Charts

/// How well your usage is timed, what it costs you, and exactly what to change.
struct InsightsView: View {
    @EnvironmentObject private var store: DataStore
    @EnvironmentObject private var garage: Garage
    /// A car on a slow charger: its long, steady charges count as car charging.
    private var slowKW: Double? { garage.cars.map(\.chargeKW).filter { $0 < SlowCharges.slowKW }.min() }
    @State private var days = 30
    @State private var insights: Insights?
    @State private var showAllLoads = false
    @State private var path: [String] = Demo.isOn && ["battery", "solar"].contains(Demo.screen) ? [Demo.screen] : []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        SyncBanner()
                        Picker("Period", selection: $days) {
                            Text("30 days").tag(30)
                            Text("90 days").tag(90)
                            Text("12 months").tag(365)
                        }
                        .pickerStyle(.segmented)
                        if let ins = insights, ins.days > 0 {
                            shareCard(ins)
                            moneyCard(ins).id("tips")
                            weekCard(ins).id("hours")
                            loadsCard(ins).id("loads")
                            trendCard(ins).id("days")
                            NavigationLink(value: "battery") { BatteryTeaser() }
                                .buttonStyle(.plain)
                                .id("battery")
                            NavigationLink(value: "solar") { SolarTeaser() }
                                .buttonStyle(.plain)
                        } else if insights != nil {
                            Card {
                                EmptyNote(symbol: "lightbulb", title: "Nothing to analyse yet",
                                          text: store.hasToken
                                            ? "Insights need a few full days of usage from DataHub."
                                            : "Connect Eloverblik in Settings, and Strøm+ shows where you can save.")
                            }
                        } else {
                            ProgressView().padding(40)
                        }
                    }
                    .padding(.top, 8)
                    .page()
                }
                .background(Color(.systemGroupedBackground))
                .modifier(DemoScroll(proxy: proxy))
            }
            .navigationTitle("Insights")
            .navigationDestination(for: String.self) { page in
                if page == "solar" { SolarView() } else { BatteryView() }
            }
            .refreshable { await store.sync(force: true) }
            .task(id: "\(days)-\(store.revision)-\(slowKW ?? 0)") { insights = Analysis.insights(store, days: days, slowChargeKW: slowKW) }
        }
    }


    // MARK: - Share

    @Environment(\.dynamicTypeSize) private var typeSize

    private func shareCard(_ ins: Insights) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
        let streak = self.streak(ins)
        return Card {
            layout {
                UsageClock(ins: ins)
                    .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 2) {
                        Text(ins.grade).font(.title3.weight(.bold))
                        InfoButton(title: "Cheap-hour share", text: Explain.share)
                    }
                    Text(summaryText(ins))
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let before = ins.previousShare, abs(ins.share - before) >= 0.01 {
                            let up = ins.share > before
                            Chip(text: up ? "▲ Up from \(Format.percent(before))" : "▼ Down from \(Format.percent(before))",
                                 color: up ? Theme.saving : .orange)
                        }
                        if streak >= 2 { Chip(text: "🔥 \(streak) days in a row", color: .orange) }
                    }
                }
            }
            let goal = ins.potentialShare
            if goal >= ins.share + 0.03 {
                GoalBar(now: ins.share, goal: goal)
            }
        }
    }

    private func summaryText(_ ins: Insights) -> AttributedString {
        let share = Format.percent(ins.share)
        let effect = Format.krRound(abs(ins.monthEffect))
        let text: String
        if ins.monthEffect >= 1 {
            text = String(localized: "\(share) of your power ran at cheap hours. That saves you **\(effect) a month**.")
        } else if ins.monthEffect > -1 {
            text = String(localized: "\(share) of your power ran at cheap hours, about what spreading it evenly gives.")
        } else if ins.share > 1.0 / 3 {
            text = String(localized: "\(share) ran at cheap hours, but the dear hours still cost you **\(effect) a month** extra.")
        } else {
            text = String(localized: "Only \(share) ran at cheap hours. That costs you **\(effect) a month** extra.")
        }
        return (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }

    /// Days in a row, ending with the newest, that beat using power evenly.
    private func streak(_ ins: Insights) -> Int {
        var n = 0
        for d in ins.dayShares.reversed() { if d.split.cheapShare > 1.0 / 3 { n += 1 } else { break } }
        return n
    }

    // MARK: - Money and actions

    private func moneyCard(_ ins: Insights) -> some View {
        let top = max(ins.monthPaid, ins.monthEven, 1)
        return Card {
            CardTitle(title: "Your power bill a month", subtitle: "Same power, three ways. Fixed fees not included.", info: Explain.money)
            VStack(spacing: 10) {
                BillRow(label: "You now", amount: ins.monthPaid, top: top, color: Color(.systemGray), bold: true)
                BillRow(label: "Spread evenly", amount: ins.monthEven, top: top, color: Color(.systemGray3))
                BillRow(label: "With the tips", amount: ins.monthBest, top: top, color: Theme.saving, bold: true)
            }
            if ins.actionTotal >= 1 {
                Text("The tips below save **\(Format.krRound(ins.actionTotal))** a month, about \(Format.krRound(ins.actionTotal * 12)) a year.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.saving.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(ins.actions) { action in
                Divider()
                ActionRow(action: action)
            }
            if ins.events.contains(where: { $0.kind == .cooking }) {
                Text("Cooking around dinner isn't counted: it happens when you eat.")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
        }
    }

    // MARK: - Week

    private func weekCard(_ ins: Insights) -> some View {
        Card {
            CardTitle(title: "When you use power", subtitle: "Average per hour, by weekday. Darker is more.", info: Explain.yourDay)
            WeekHeatmap(ins: ins)
            Group {
                if let hot = ins.hotSpot {
                    Text("**\(WeekHeatmap.longDays[hot.weekday]) \(Format.hourRanges(hot.hours))** stands out: \(Format.kWh(hot.kWh)) on average, at the dearest time of day.")
                } else {
                    Text("**\(Format.hourRanges(ins.dearestHours))** is the dearest time of day.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Big loads

    private func loadsCard(_ ins: Insights) -> some View {
        let movable = ins.events.filter { $0.movable && $0.saving >= 0.5 }
        let shown = Array(movable.prefix(showAllLoads ? 20 : 3))
        return Card {
            CardTitle(title: "Runs worth moving",
                      subtitle: "The same run, started at the cheapest time within 12 hours.", info: Explain.bigLoads)
            if shown.isEmpty {
                Label("Nothing to move: your big runs already start at good times.", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.saving.ink)
            }
            ForEach(shown) { e in
                LoadRow(event: e)
                if e != shown.last { Divider() }
            }
            if movable.count > 3 {
                Button(showAllLoads ? "Show fewer" : "Show \(min(20, movable.count) - 3) more") {
                    withAnimation { showAllLoads.toggle() }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
    }

    // MARK: - Trend

    private struct TrendPoint: Identifiable {
        var start: Date
        var split: LevelSplit
        var id: Date { start }
    }

    private func trend(_ ins: Insights) -> [TrendPoint] {
        guard days > 30 else { return ins.dayShares.map { TrendPoint(start: $0.day, split: $0.split) } }
        // Longer periods: one bar per week.
        let weeks = Dictionary(grouping: ins.dayShares) { Time.calendar.dateInterval(of: .weekOfYear, for: $0.day)?.start ?? $0.day }
        return weeks.map { start, list in TrendPoint(start: start, split: list.reduce(LevelSplit()) { $0 + $1.split }) }
            .sorted { $0.start < $1.start }
    }

    private func trendCard(_ ins: Insights) -> some View {
        let points = trend(ins)
        let even = 100.0 / 3
        let good = points.filter { $0.split.cheapShare * 100 > even }.count
        let barUnit: Calendar.Component = days > 30 ? .weekOfYear : .day
        return Card {
            CardTitle(title: "Day by day",
                      subtitle: days > 30 ? "Power used at cheap hours. \(good) of \(points.count) weeks beat spreading it evenly." : "Power used at cheap hours. \(good) of \(points.count) days beat spreading it evenly.", info: Explain.trend)
            Chart {
                ForEach(points) { p in
                    let v = p.split.cheapShare * 100
                    BarMark(x: .value("When", p.start, unit: barUnit), y: .value("Cheap", v))
                        .foregroundStyle(v > even ? Level.cheap.color : Color(.systemGray3))
                        .cornerRadius(2)
                }
                RuleMark(y: .value("Even", even))
                    .foregroundStyle(Color.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: 1) {
                        Text("even 33 %").font(.caption2.weight(.semibold)).foregroundStyle(Color.muted)
                            .padding(.horizontal, 4)
                            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                    }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) { v in
                    AxisGridLine()
                    AxisValueLabel { if let p = v.as(Int.self) { Text("\(p) %") } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .environment(\.timeZone, Time.zone)
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
            .frame(height: 120)
        }
    }
}

// MARK: - Pieces

struct Chip: View {
    let text: LocalizedStringKey
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color.ink)
            .background(color.opacity(0.12), in: Capsule())
            .lineLimit(1)
    }
}

/// Your average day as a clock: a ray per hour, as long as the power you use in it, in the colour of what
/// that hour usually costs. Noon at the top, like the price clock. The cheap share stands in the middle.
struct UsageClock: View {
    let ins: Insights

    var body: some View {
        let scale = Level.Scale(ins.hours.compactMap(\.price))
        let bars = ins.hours.map { h in
            DialBar(start: Date(timeIntervalSince1970: Double(h.hour) * 3600), position: Double(h.hour) + 0.5, span: 1,
                    price: h.kWh, level: h.price.map { scale.level($0) } ?? .normal)
        }
        let cheap = ins.split.share(.cheap)
        PriceDialFace(bars: bars, now: .now, compact: true, plain: true)
            .overlay {
                VStack(spacing: -1) {
                    Text(Format.percent(cheap))
                        .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(Level.cheap.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("cheap").font(.caption2).foregroundStyle(Color.muted)
                }
                .frame(maxWidth: 58)
                .dynamicTypeSize(...DynamicTypeSize.large)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Format.percent(cheap)) of your power at cheap hours")
    }
}

/// Where the cheap share is now, where the tips take it, and what even use gives.
struct GoalBar: View {
    let now: Double
    let goal: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Now **\(Format.percent(now))**")
                Spacer()
                Text("With the tips below **\(Format.percent(goal))**").foregroundStyle(Theme.saving.ink)
            }
            .font(.subheadline.monospacedDigit())
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule().fill(Theme.saving.opacity(0.25)).frame(width: w * min(1, goal))
                    Capsule().fill(Theme.saving).frame(width: w * min(1, now))
                    Rectangle().fill(.primary.opacity(0.55)).frame(width: 2, height: 16).offset(x: w / 3 - 1)
                }
            }
            .frame(height: 10)
            GeometryReader { geo in
                Text("even 33 %").font(.caption2).foregroundStyle(Color.muted).fixedSize()
                    .offset(x: geo.size.width / 3 - 24)
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One horizontal bar of the monthly bill comparison.
struct BillRow: View {
    let label: LocalizedStringKey
    let amount: Double
    let top: Double
    let color: Color
    var bold = false
    @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 104

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.subheadline.weight(bold ? .semibold : .regular))
                .frame(width: labelWidth, alignment: .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(color)
                    .frame(width: max(4, geo.size.width * amount / top))
            }
            .frame(height: 22)
            Text(Format.krRound(amount))
                .font(.subheadline.weight(bold ? .bold : .regular).monospacedDigit())
                .foregroundStyle(color == Theme.saving ? Theme.saving.ink : .primary)
                .frame(width: 72, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ActionRow: View {
    let action: SavingAction

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: action.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(action.title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 6)
                    Text(action.maybe ? "up to \(Format.krRound(action.perMonth))/mo" : "\(Format.krRound(action.perMonth))/mo")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(action.maybe ? Color.muted : Theme.saving.ink)
                        .fixedSize()
                }
                Text(action.detail)
                    .font(.footnote)
                    .foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Weekdays down, hours across: how much power you use when, under a strip of the usual price.
struct WeekHeatmap: View {
    let ins: Insights
    /// One letter per weekday, Monday first, in the app's language.
    static let shortDays: [String] = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Format.locale
        let s = cal.veryShortStandaloneWeekdaySymbols
        return Array(s[1...]) + [s[0]]
    }()
    static let longDays = [String(localized: "Mondays"), String(localized: "Tuesdays"), String(localized: "Wednesdays"),
                           String(localized: "Thursdays"), String(localized: "Fridays"), String(localized: "Saturdays"),
                           String(localized: "Sundays")]

    var body: some View {
        let top = max(0.01, ins.week.flatMap { $0 }.max() ?? 0.01)
        let scale = Level.Scale(ins.hours.compactMap(\.price))
        let hot = ins.hotSpot
        let labelWidth: CGFloat = 16
        let spacing: CGFloat = 2
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: spacing) {
                Text("").frame(width: labelWidth)
                ForEach(0..<24, id: \.self) { h in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(ins.hours[h].price.map { scale.level($0).color } ?? .gray)
                        .frame(height: 5)
                }
            }
            ForEach(0..<7, id: \.self) { d in
                HStack(spacing: spacing) {
                    Text(Self.shortDays[d]).font(.caption2.weight(.medium)).foregroundStyle(Color.muted)
                        .frame(width: labelWidth, alignment: .leading)
                    ForEach(0..<24, id: \.self) { h in
                        let v = ins.week[d][h] / top
                        let marked = hot.map { $0.weekday == d && $0.hours.contains(h) } ?? false
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(Theme.usage.opacity(0.07 + 0.93 * pow(v, 0.75)))
                            .overlay {
                                if marked {
                                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                        .stroke(Level.expensive.color, lineWidth: 1.5)
                                }
                            }
                            .frame(height: 15)
                    }
                }
            }
            HStack(spacing: spacing) {
                Text("").frame(width: labelWidth)
                ForEach(0..<24, id: \.self) { h in
                    Text(h % 6 == 0 ? String(format: "%02d", h) : "")
                        .font(.caption2)
                        .foregroundStyle(Color.muted)
                        .fixedSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Usage by weekday and hour")
    }
}

struct LoadRow: View {
    let event: LoadEvent

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: event.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Format.shortDay(Time.date(event.start))) · \(Format.span(event.start, event.end))")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Text("\(event.title) · \(Format.kWh(event.kWh)) · \(Format.krWhole(event.cost))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("From \(Format.time(event.bestStart)): \(Format.krWhole(event.bestCost))")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(Theme.saving.ink)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(event.saving >= 10 ? Format.krRound(event.saving) : Format.kr(event.saving))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.saving.ink)
                Text("to save").font(.caption2).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
