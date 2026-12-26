import Foundation

// Kept free of the rest of the app (only Time and ChargeSession), so tools/charger-check can build it on its own
// and check it gives the same numbers as the Android app.

/// Charges from a slow charger: a normal socket or a small box at 1.4–3.7 kW. They are too small for the usual
/// search (a big, short step), so they are found by their own shape: a long, steady step of about the charger's
/// power above the house's always-on level, often across midnight.
enum SlowCharges {
    /// Shortest charge counted: 2 hours.
    static let minQuarters = 8
    /// Smallest charge counted, in kWh from the wall.
    static let minKWh = 3.0
    /// Charger power (kW) below which the car's charges are looked for this way.
    static let slowKW = 6.0

    /// Charges of about `kW` between two dates, priced per 15 minutes.
    static func find(usage: (Slot) -> Double?, price: (Slot) -> Double?, from: Date, to: Date, kW: Double) -> [ChargeSession] {
        let (slots, extra) = extraOverBase(usage: usage, from: from, to: to)
        let n = slots.count
        let q = kW / 4   // kWh in a quarter at full power
        let on = 0.6 * q
        let edge = 0.4 * q
        var out: [ChargeSession] = []
        var i = 0
        while i < n {
            guard extra[i] >= on else { i += 1; continue }
            var j = i
            // One quiet quarter inside a charge is allowed (the car pausing, or a meter reading on the edge).
            while j + 1 < n && (extra[j + 1] >= on || (j + 2 < n && extra[j + 2] >= on && !extra[j + 1].isNaN)) { j += 1 }
            // A charge rarely starts or stops on a quarter: half-full quarters on each side belong to it.
            let a = i > 0 && extra[i - 1] >= edge ? i - 1 : i
            let b = j + 1 < n && extra[j + 1] >= edge ? j + 1 : j
            let inner = Array(extra[i...j])
            let steady = Double(inner.filter { $0 >= on && $0 <= 1.6 * q }.count) >= 0.7 * Double(inner.count)
            let median = inner.sorted()[inner.count / 2]
            let profile = (a...b).map { k in extra[k].isNaN ? 0 : min(max(0, extra[k]), 1.1 * q) }
            let kWh = profile.reduce(0, +)
            let prices = (a...b).map { price(slots[$0]) }
            defer { i = max(j, b) + 1 }
            guard j - i + 1 >= minQuarters, kWh >= minKWh, steady, median <= 1.6 * q, prices.allSatisfy({ $0 != nil }) else { continue }
            let first = slots[a]
            let cost = zip(profile, prices).reduce(0) { $0 + $1.0 * $1.1! }
            let best = bestStart(price: price, first: first, profile: profile, cost: cost)
            out.append(ChargeSession(start: first, end: slots[b] + 1, kWh: kWh, cost: cost, bestStart: best.0, bestCost: best.1))
        }
        return out
    }

    /// Days in [from, to) with (almost) all their meter data.
    static func meterDays(usage: (Slot) -> Double?, from: Date, to: Date) -> Int {
        var n = 0
        var day = Time.startOfDay(from)
        while day < to {
            let next = Time.addDays(1, to: day)
            let slots = Time.slots(day, next)
            if slots.filter({ usage($0) != nil }).count >= slots.count - 8 { n += 1 }
            day = next
        }
        return n
    }

    /// kWh above the day's always-on level for every quarter in [from, to); NaN where the day or the quarter is unknown.
    private static func extraOverBase(usage: (Slot) -> Double?, from: Date, to: Date) -> ([Slot], [Double]) {
        var slots: [Slot] = []
        var extra: [Double] = []
        var day = Time.startOfDay(from)
        while day < to {
            let next = Time.addDays(1, to: day)
            let daySlots = Array(Time.slots(day, next))
            let use = daySlots.map { usage($0) }
            let known = use.compactMap { $0 }.sorted()
            let base: Double? = known.count >= daySlots.count - 8 ? known[known.count / 5] : nil
            for (k, s) in daySlots.enumerated() {
                slots.append(s)
                if let base, let u = use[k] { extra.append(u - base) } else { extra.append(.nan) }
            }
            day = next
        }
        return (slots, extra)
    }

    /// The same charge at the cheapest start within 12 hours either side, as for other runs.
    private static func bestStart(price: (Slot) -> Double?, first: Slot, profile: [Double], cost: Double) -> (Slot, Double) {
        var bestStart = first, bestCost = cost
        for shift in -48...48 where shift != 0 {
            var c = 0.0
            var ok = true
            for (k, kwh) in profile.enumerated() {
                guard let p = price(first + shift + k) else { ok = false; break }
                c += kwh * p
            }
            if ok && c < bestCost - 0.005 { bestCost = c; bestStart = first + shift }
        }
        return (bestStart, bestCost)
    }
}

/// What the same charges would have cost with a faster home charger.
struct ChargerUpgrade {
    /// A charger of `kW`; the car takes `effectiveKW` of it. `cost` is what the same charges would have cost.
    struct Option: Hashable {
        var kW: Double
        var effectiveKW: Double
        var cost: Double
        var limited: Bool { effectiveKW < kW - 0.05 }
    }

    /// What the car charges at now.
    var nowKW: Double
    /// The most the car itself takes on AC, when the model is known.
    var carLimitKW: Double?
    var charges: Int
    /// Days of meter data the charges come from.
    var days: Int
    /// What the charges cost.
    var cost: Double
    var options: [Option]

    func saving(_ o: Option) -> Double { max(0, cost - o.cost) }
    func perYear(_ o: Option) -> Double { days > 0 ? saving(o) * 365 / Double(days) : 0 }

    static let sizes = [11.0, 22.0]

    /// Each charge's kWh put in its cheapest quarters at the faster charger's power, within the hours it charged
    /// (the car was surely plugged in then). Charging losses and the charger's own price are left out.
    static func of(price: (Slot) -> Double?, nowKW: Double, carLimitKW: Double?, sessions: [ChargeSession], cost: Double, days: Int) -> ChargerUpgrade? {
        guard !sessions.isEmpty, days > 0 else { return nil }
        let options = sizes.map { kW -> Option in
            let eff = min(kW, carLimitKW ?? kW)
            return Option(kW: kW, effectiveKW: eff, cost: sessions.reduce(0) { $0 + (cheapest(price: price, $1, kW: eff) ?? $1.cost) })
        }.filter { $0.effectiveKW > nowKW + 0.5 }
        // 22 kW on an 11 kW car is the 11 kW answer.
        .reduce(into: [Option]()) { kept, o in if !kept.contains(where: { $0.effectiveKW == o.effectiveKW }) { kept.append(o) } }
        guard !options.isEmpty else { return nil }
        return ChargerUpgrade(nowKW: nowKW, carLimitKW: carLimitKW, charges: sessions.count, days: days, cost: cost, options: options)
    }

    /// The charge's kWh at `kW` in the cheapest quarters of the time it charged; nil if a price is missing.
    static func cheapest(price: (Slot) -> Double?, _ s: ChargeSession, kW: Double) -> Double? {
        var prices: [Double] = []
        for slot in s.start..<s.end {
            guard let p = price(slot) else { return nil }
            prices.append(p)
        }
        prices.sort()
        let cap = kW / 4
        var left = s.kWh
        var cost = 0.0
        for p in prices {
            if left <= 0 { break }
            let k = min(cap, left)
            cost += k * p
            left -= k
        }
        return left > 1e-9 ? nil : cost
    }
}
