import Foundation

/// Usage and cost grouped into bars for one screen of the Usage tab.
enum Resolution: String, CaseIterable, Identifiable {
    case quarter, hour, day, month, year
    var id: String { rawValue }

    var label: String {
        switch self {
        case .quarter: "15 min"
        case .hour: String(localized: "Hour")
        case .day: String(localized: "Day")
        case .month: String(localized: "Month")
        case .year: String(localized: "Year")
        }
    }

    /// The calendar span one screen shows.
    var page: Calendar.Component? {
        switch self {
        case .quarter, .hour: .day
        case .day: .month
        case .month: .year
        case .year: nil
        }
    }

    var step: Calendar.Component {
        switch self {
        case .quarter: .minute
        case .hour: .hour
        case .day: .day
        case .month: .month
        case .year: .year
        }
    }
}

/// Usage split by how cheap each quarter was within its own day.
struct LevelSplit: Hashable {
    var kWh: [Double] = [0, 0, 0]
    var cost: [Double] = [0, 0, 0]

    mutating func add(_ level: Level, kWh k: Double, cost c: Double = 0) {
        kWh[level.rawValue] += k
        cost[level.rawValue] += c
    }

    static func + (a: LevelSplit, b: LevelSplit) -> LevelSplit {
        LevelSplit(kWh: zip(a.kWh, b.kWh).map(+), cost: zip(a.cost, b.cost).map(+))
    }

    static func - (a: LevelSplit, b: LevelSplit) -> LevelSplit {
        LevelSplit(kWh: zip(a.kWh, b.kWh).map { max(0, $0 - $1) }, cost: zip(a.cost, b.cost).map { max(0, $0 - $1) })
    }

    var totalKWh: Double { kWh.reduce(0, +) }
    func share(_ level: Level) -> Double { totalKWh > 0.0001 ? kWh[level.rawValue] / totalKWh : 0 }
    /// Share of the power used in the day's cheapest third.
    var cheapShare: Double { share(.cheap) }
}

struct Bucket: Identifiable, Hashable {
    var start: Date
    var end: Date
    var kWh: Double
    var cost: Double
    /// Parts of `cost`: spot, grid with tariffs and tax, supplier add-on (all with VAT).
    var spotCost = 0.0
    var gridCost = 0.0
    var supplierCost = 0.0
    /// What the same kWh would have cost spread evenly over each day.
    var evenCost = 0.0
    var split = LevelSplit()
    var hasUsage: Bool
    /// Days in the bucket with usage data, to flag partial months and years.
    var daysWithUsage = 0
    var id: Date { start }
    var paidPrice: Double? { kWh > 0.0001 ? cost / kWh : nil }
}

struct PageSummary {
    var kWh = 0.0
    var cost = 0.0
    var spotCost = 0.0
    var gridCost = 0.0
    var supplierCost = 0.0
    var evenCost = 0.0
    var split = LevelSplit()
    var days = 0
    var paidPrice: Double? { kWh > 0.0001 ? cost / kWh : nil }
}

/// The current month so far and where the bill is heading.
struct MonthStatus {
    var month: Date
    var kWh: Double
    var cost: Double
    var days: Int
    var daysInMonth: Int
    var fixedPerMonth: Double
    var split = LevelSplit()
    /// The previous month's average cost per day, for comparison.
    var previousPerDay: Double?
    var forecast: Double { days > 0 ? cost / Double(days) * Double(daysInMonth) + fixedPerMonth : fixedPerMonth }
    var change: Double? {
        guard let p = previousPerDay, p > 0.1, days >= 7 else { return nil }
        return (cost / Double(days) - p) / p
    }
}

@MainActor
enum Analysis {
    /// Bars for one page starting at `pageStart`.
    static func buckets(_ store: DataStore, _ res: Resolution, pageStart: Date) -> [Bucket] {
        let cal = Time.calendar
        let (from, to) = pageRange(store, res, pageStart)
        var out: [Bucket] = []
        var t = from
        let stepValue = res == .quarter ? 15 : 1
        while t < to {
            let next = min(cal.date(byAdding: res.step, value: stepValue, to: t) ?? to, to)
            out.append(bucket(store, t, next))
            t = next
        }
        return out
    }

    static func pageRange(_ store: DataStore, _ res: Resolution, _ pageStart: Date) -> (Date, Date) {
        let cal = Time.calendar
        if let page = res.page {
            return (pageStart, cal.date(byAdding: page, value: 1, to: pageStart) ?? pageStart)
        }
        let first = store.firstUsageSlot.map(Time.date) ?? .now
        let from = cal.dateInterval(of: .year, for: first)?.start ?? first
        let to = cal.dateInterval(of: .year, for: .now)?.end ?? .now
        return (from, to)
    }

    static func bucket(_ store: DataStore, _ from: Date, _ to: Date) -> Bucket {
        var b = Bucket(start: from, end: to, kWh: 0, cost: 0, hasUsage: false)
        var usageSlots = 0
        for s in Time.slots(from, to) {
            guard let u = store.usage[s] else { continue }
            b.hasUsage = true
            usageSlots += 1
            b.kWh += u
            guard let parts = store.parts(s) else { continue }
            b.spotCost += u * parts.spot
            b.gridCost += u * parts.grid
            b.supplierCost += u * parts.supplier
            if let day = store.day(s) {
                b.evenCost += u * day.average
                b.split.add(day.scale.level(parts.total), kWh: u, cost: u * parts.total)
            }
        }
        b.cost = b.spotCost + b.gridCost + b.supplierCost
        b.daysWithUsage = Int((Double(usageSlots) / 96).rounded())
        return b
    }

    static func summary(_ buckets: [Bucket], store: DataStore) -> PageSummary {
        var s = PageSummary()
        var slots = 0.0
        for b in buckets {
            s.kWh += b.kWh
            s.cost += b.cost
            s.spotCost += b.spotCost
            s.gridCost += b.gridCost
            s.supplierCost += b.supplierCost
            s.evenCost += b.evenCost
            s.split = s.split + b.split
            if b.hasUsage { slots += Double(b.daysWithUsage) }
        }
        s.days = Int(slots)
        if s.days == 0, buckets.contains(where: \.hasUsage) { s.days = 1 }
        return s
    }

    /// Usage split by price level over a span.
    static func split(_ store: DataStore, _ from: Date, _ to: Date) -> LevelSplit {
        var out = LevelSplit()
        for s in Time.slots(from, to) {
            if let u = store.usage[s], let l = store.dayLevel(s) { out.add(l, kWh: u) }
        }
        return out
    }

    /// The month of the newest usage data, with a forecast for the whole bill.
    static func month(_ store: DataStore) -> MonthStatus? {
        guard let latest = store.latestUsageDay else { return nil }
        let cal = Time.calendar
        guard let month = cal.dateInterval(of: .month, for: latest) else { return nil }
        let end = Time.addDays(1, to: latest)
        let now = bucket(store, month.start, end)
        guard now.hasUsage else { return nil }
        let days = cal.dateComponents([.day], from: month.start, to: end).day ?? 1
        var previous: Double?
        if let prevStart = cal.date(byAdding: .month, value: -1, to: month.start) {
            let p = bucket(store, prevStart, month.start)
            if p.daysWithUsage >= 20 { previous = p.cost / Double(p.daysWithUsage) }
        }
        return MonthStatus(month: month.start, kWh: now.kWh, cost: now.cost, days: days,
                           daysInMonth: cal.range(of: .day, in: .month, for: month.start)?.count ?? 30,
                           fixedPerMonth: store.setup.monthlyFixed, split: now.split, previousPerDay: previous)
    }
}

// MARK: - Insights

struct LoadEvent: Identifiable, Hashable {
    enum Kind { case car, cooking, appliance }

    var start: Slot
    var end: Slot
    var kWh: Double
    var cost: Double
    var bestStart: Slot
    var bestCost: Double
    var peakKW: Double
    /// Where the run's kWh fell (by the day's price levels), as it ran and at the best start.
    var split = LevelSplit()
    var bestSplit = LevelSplit()
    /// Part of a slow charger's charge (found by its own shape).
    var charge = false
    var id: Slot { start }
    var length: Int { end - start }
    var paidPrice: Double { kWh > 0 ? cost / kWh : 0 }

    /// A guess from size, power and time of day. Cooking happens when you eat, so it is never counted as movable.
    var kind: Kind {
        if charge || (peakKW >= 6 && kWh >= 5) { return .car }
        let hour = Time.hourOfDay(start)
        if (16...18).contains(hour) && length <= 8 { return .cooking }
        return .appliance
    }

    var movable: Bool { kind != .cooking }
    var saving: Double { movable ? max(0, cost - bestCost) : 0 }

    var title: String {
        switch kind {
        case .car: String(localized: "Car charging")
        case .cooking: String(localized: "Cooking")
        case .appliance: String(localized: "Washer, dryer or dishwasher")
        }
    }

    var symbol: String {
        switch kind {
        case .car: "car.fill"
        case .cooking: "frying.pan.fill"
        case .appliance: "washer.fill"
        }
    }
}

struct HourStat: Identifiable, Hashable {
    var hour: Int
    var kWh: Double       // average per day
    var price: Double?    // average full price
    var id: Int { hour }
}

struct DayShare: Identifiable, Hashable {
    var day: Date
    var split: LevelSplit
    var id: Date { day }
}

/// One concrete thing to do, with what it is worth.
struct SavingAction: Identifiable {
    var id: String
    var symbol: String
    var title: String
    var detail: String
    var perMonth: Double
    /// Only worth it if something is found; not part of the total.
    var maybe = false
}

/// A weekday and hours where a lot of power is used at a dear time.
struct HotSpot {
    var weekday: Int      // 0 = Monday
    var hours: [Int]
    var kWh: Double       // per such weekday, on average
}

struct Insights {
    var from: Date
    var to: Date
    var days: Int
    var summary = PageSummary()
    var hours: [HourStat] = []
    /// Average kWh by weekday (0 = Monday) and hour.
    var week: [[Double]] = Array(repeating: Array(repeating: 0, count: 24), count: 7)
    var events: [LoadEvent] = []
    var baseloadKW = 0.0
    var dayShares: [DayShare] = []
    /// Cheap share over the same number of days just before, for the trend.
    var previousShare: Double?

    var split: LevelSplit { summary.split }
    var share: Double { split.cheapShare }

    /// Scales a total over the period to a month.
    func perMonth(_ total: Double) -> Double { days > 0 ? total / Double(days) * 30.4 : 0 }

    /// The three bills, per month, for the power you used (fixed fees left out).
    var monthPaid: Double { perMonth(summary.cost) }
    var monthEven: Double { perMonth(summary.evenCost) }
    var monthBest: Double { monthPaid - actionTotal }

    /// What timing is worth a month against spreading the same power evenly. Negative costs you.
    var monthEffect: Double { monthEven - monthPaid }

    /// Graded on money, because that is what timing is for.
    var grade: String {
        guard summary.kWh > 0, monthEven > 0 else { return String(localized: "No data yet") }
        switch monthEffect / monthEven {
        case 0.08...: return String(localized: "Great timing")
        case 0.02..<0.08: return String(localized: "Good timing")
        case -0.02..<0.02: return String(localized: "About even")
        default: return String(localized: "Room to improve")
        }
    }

    /// The runs behind the actions, so the money, the share and the list all agree.
    private var countedKinds: Set<LoadEvent.Kind> {
        var kinds: Set<LoadEvent.Kind> = []
        if perMonth(saving(.car)) >= 5 { kinds.insert(.car) }
        if perMonth(saving(.appliance)) >= 3 { kinds.insert(.appliance) }
        return kinds
    }

    private func saving(_ kind: LoadEvent.Kind) -> Double {
        events.filter { $0.kind == kind }.reduce(0) { $0 + $1.saving }
    }

    var counted: [LoadEvent] {
        let kinds = countedKinds
        return events.filter { kinds.contains($0.kind) && $0.saving > 0 }
    }

    /// The cheap share if the counted runs had started at their best time.
    var potentialShare: Double {
        let moved = counted.reduce(split) { ($0 - $1.split) + $1.bestSplit }
        return moved.cheapShare
    }

    var cheapestHours: [Int] {
        hours.filter { $0.price != nil }.sorted { $0.price! < $1.price! }.prefix(4).map(\.hour).sorted()
    }

    var dearestHours: [Int] {
        hours.filter { $0.price != nil }.sorted { $0.price! > $1.price! }.prefix(4).map(\.hour).sorted()
    }

    /// The weekday that uses the most power in the dearest hours, if it stands out.
    var hotSpot: HotSpot? {
        let dear = dearestHours
        guard !dear.isEmpty else { return nil }
        let totals = week.map { row in dear.reduce(0) { $0 + row[$1] } }
        guard let best = totals.indices.max(by: { totals[$0] < totals[$1] }) else { return nil }
        let others = totals.enumerated().filter { $0.offset != best }.map(\.element)
        let typical = others.reduce(0, +) / Double(max(1, others.count))
        guard totals[best] >= 2, totals[best] >= typical * 1.6 else { return nil }
        return HotSpot(weekday: best, hours: dear, kWh: totals[best])
    }

    private func mostCommonHour(_ slots: [Slot]) -> Int? {
        let counts = Dictionary(grouping: slots, by: Time.hourOfDay).mapValues(\.count)
        return counts.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
    }

    /// What to change, biggest first, in kr per month.
    var actions: [SavingAction] {
        var out: [SavingAction] = []
        let kinds = countedKinds
        if kinds.contains(.car) {
            let late = events.filter { $0.kind == .car && $0.saving >= 5 }
            let fromHour = mostCommonHour(late.map(\.start))
            let toHour = mostCommonHour(late.map(\.bestStart))
            let to = toHour.map { String(format: "%02d:00", $0) } ?? String(localized: "night")
            let habit = fromHour.map { String(localized: "Costly charges start around \(String(format: "%02d:00", $0)).") + " " } ?? ""
            out.append(SavingAction(id: "car", symbol: "car.fill", title: String(localized: "Charge the car from \(to)"),
                                    detail: habit + String(localized: "Schedule it in the car app, or use Plan."),
                                    perMonth: perMonth(saving(.car))))
        }
        if kinds.contains(.appliance) {
            let cheap = cheapestHours.isEmpty ? String(localized: "night") : Format.hourRanges(cheapestHours)
            out.append(SavingAction(id: "machines", symbol: "washer.fill", title: String(localized: "Delay the machines"),
                                    detail: String(localized: "Washer, dryer, dishwasher: use the delay timer to run at \(cheap)."),
                                    perMonth: perMonth(saving(.appliance))))
        }
        out.sort { $0.perMonth > $1.perMonth }
        if baseloadKW >= 0.15, days > 0, summary.kWh > 0 {
            let price = summary.evenCost / summary.kWh
            out.append(SavingAction(id: "base", symbol: "powerplug.fill", title: String(localized: "Find what is always on"),
                                    detail: String(localized: "\(Format.kW(baseloadKW)) runs day and night. Each 100 W you switch off (old freezer, standby) saves this."),
                                    perMonth: 0.1 * 24 * 30.4 * price, maybe: true))
        }
        return out
    }

    var actionTotal: Double { actions.filter { !$0.maybe }.reduce(0) { $0 + $1.perMonth } }
}

extension Analysis {
    /// How you used power over the `days` days ending with the newest usage data. `slowChargeKW`: a car on a slow
    /// charger, whose long steady charges count as car charging.
    static func insights(_ store: DataStore, days: Int, slowChargeKW: Double? = nil) -> Insights {
        let end = store.latestUsageDay.map { Time.addDays(1, to: $0) } ?? Time.startOfDay(.now)
        let start = Time.addDays(-days, to: end)
        var ins = Insights(from: start, to: end, days: 0)
        let previous = split(store, Time.addDays(-days, to: start), start)
        if previous.totalKWh > 1 { ins.previousShare = previous.cheapShare }

        var hourKWh = [Double](repeating: 0, count: 24)
        var hourPrice = [Double](repeating: 0, count: 24)
        var hourPriceN = [Int](repeating: 0, count: 24)
        var weekKWh = Array(repeating: [Double](repeating: 0, count: 24), count: 7)
        var weekDays = [Int](repeating: 0, count: 7)
        var baseloads: [Double] = []
        var total = PageSummary()
        var day = start
        var dayCount = 0
        while day < end {
            let next = Time.addDays(1, to: day)
            let slots = Array(Time.slots(day, next))
            let use = slots.map { store.usage[$0] }
            defer { day = next }
            guard use.compactMap({ $0 }).count >= slots.count - 8 else { continue }
            dayCount += 1
            let weekday = (Time.calendar.component(.weekday, from: day) + 5) % 7
            weekDays[weekday] += 1

            let b = bucket(store, day, next)
            total.kWh += b.kWh
            total.cost += b.cost
            total.spotCost += b.spotCost
            total.gridCost += b.gridCost
            total.supplierCost += b.supplierCost
            total.evenCost += b.evenCost
            total.split = total.split + b.split
            if b.kWh > 0 { ins.dayShares.append(DayShare(day: day, split: b.split)) }

            for i in slots.indices {
                guard let u = use[i] else { continue }
                let h = Time.hourOfDay(slots[i])
                hourKWh[h] += u
                weekKWh[weekday][h] += u
                if let p = store.price(slots[i]) { hourPrice[h] += p; hourPriceN[h] += 1 }
            }

            // Always-on level: the 20th percentile quarter.
            let sortedUse = use.compactMap { $0 }.sorted()
            let base = sortedUse[sortedUse.count / 5]
            baseloads.append(base * 4)

            ins.events += events(store, slots: slots, use: use, base: base)
        }

        if let slowChargeKW {
            let slow = SlowCharges.find(usage: { store.usage[$0] }, price: { store.price($0) }, from: start, to: end, kW: slowChargeKW)
            for k in ins.events.indices where slow.contains(where: { $0.start < ins.events[k].end && ins.events[k].start < $0.end }) {
                ins.events[k].charge = true
            }
        }
        ins.days = dayCount
        ins.summary = total
        ins.summary.days = dayCount
        ins.hours = (0..<24).map { h in
            HourStat(hour: h, kWh: dayCount > 0 ? hourKWh[h] / Double(dayCount) : 0,
                     price: hourPriceN[h] > 0 ? hourPrice[h] / Double(hourPriceN[h]) : nil)
        }
        ins.week = (0..<7).map { d in weekKWh[d].map { weekDays[d] > 0 ? $0 / Double(weekDays[d]) : 0 } }
        if !baseloads.isEmpty { ins.baseloadKW = baseloads.sorted()[baseloads.count / 2] }
        ins.events.sort { $0.saving > $1.saving }
        return ins
    }

    /// Runs of quarters well above the always-on level (≥ 1.2 kW extra), and what they would
    /// have cost if started at the cheapest time within 12 hours either side.
    static func events(_ store: DataStore, slots: [Slot], use: [Double?], base: Double) -> [LoadEvent] {
        let extra = use.map { ($0 ?? 0) - base }
        let threshold = 0.3   // kWh per quarter = 1.2 kW
        var out: [LoadEvent] = []
        var i = 0
        while i < slots.count {
            guard extra[i] >= threshold else { i += 1; continue }
            var j = i
            // Allow one quiet quarter inside a run (a pause in a programme).
            while j + 1 < slots.count && (extra[j + 1] >= threshold || (j + 2 < slots.count && extra[j + 2] >= threshold && extra[j + 1] > 0.1)) {
                j += 1
            }
            let run = Array(i...j)
            let profile = run.map { max(0, extra[$0]) }
            let kWh = profile.reduce(0, +)
            defer { i = j + 1 }
            guard kWh >= 0.75 else { continue }
            let first = slots[i]
            let prices = run.map { store.price(slots[$0]) }
            guard prices.allSatisfy({ $0 != nil }) else { continue }
            let cost = zip(profile, prices).reduce(0) { $0 + $1.0 * $1.1! }

            var bestStart = first, bestCost = cost
            for shift in -48...48 where shift != 0 {
                var c = 0.0
                var ok = true
                for (k, kwh) in profile.enumerated() {
                    guard let p = store.price(first + shift + k) else { ok = false; break }
                    c += kwh * p
                }
                if ok && c < bestCost - 0.005 { bestCost = c; bestStart = first + shift }
            }
            var split = LevelSplit(), bestSplit = LevelSplit()
            for (k, kwh) in profile.enumerated() {
                if let l = store.dayLevel(first + k) { split.add(l, kWh: kwh) }
                if let l = store.dayLevel(bestStart + k) { bestSplit.add(l, kWh: kwh) }
            }
            out.append(LoadEvent(start: first, end: slots[j] + 1, kWh: kWh, cost: cost,
                                 bestStart: bestStart, bestCost: bestCost,
                                 peakKW: (profile.max() ?? 0) * 4, split: split, bestSplit: bestSplit))
        }
        return out
    }
}
