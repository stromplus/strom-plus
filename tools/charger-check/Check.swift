import Foundation

// Prints the same as the Android app's ChargerUpgradeTest golden(): slow charges found and what a faster charger
// would save, for a house that charges its car from a normal socket every night. CI compares it with golden.txt,
// so both apps find the same charges and the same savings.
// Built with: swiftc -parse-as-library Shared/Pricing.swift StromPlus/Core/ChargerUpgrade.swift tools/charger-check/Check.swift

/// The real ChargeSession lives in Cars.swift, which needs the whole app; this one has the same fields.
struct ChargeSession: Hashable {
    var start: Slot
    var end: Slot
    var kWh: Double
    var cost: Double
    var bestStart: Slot
    var bestCost: Double
    var vehicle: String? = nil
    var exact = false
    var minutes: Int { (end - start) * 15 }
}

let from = ISO8601DateFormatter().date(from: "2026-11-30T23:00:00Z")! // 1 Dec, 00:00 in Copenhagen
let days = 14

/// Spot price in DKK/MWh: cheap from 01 to 05, dear from 17 to 20.
func spot(_ hour: Int, _ day: Int) -> Double {
    switch hour {
    case 1...4: return 200 + 10 * Double(day)
    case 17...19: return 1800 - 15 * Double(day)
    default: return 700 + 5 * Double(hour)
    }
}

@main
struct Check {
    static func main() {
        let chargeKW = 2.3
        var usage: [Slot: Double] = [:]
        var spots: [Slot: Double] = [:]
        let first = Time.slot(from)
        let end = Time.slot(Time.addDays(days, to: from))
        for s in first..<end {
            let day = (s - first) / 96
            let q = (s - first) % 96 // no clock change in December
            let hour = q / 4
            var u = 0.1
            if (7...8).contains(hour) || (17...21).contains(hour) { u += 0.15 }
            let sinceStart = q >= 80 ? q - 80 : q + 16
            let chargeQuarters = 41 + day % 3
            if day >= 1 || q >= 80 {
                if sinceStart < chargeQuarters && !(day == days - 1 && q >= 80) { u += chargeKW / 4 }
                else if sinceStart == chargeQuarters { u += chargeKW / 8 }
            }
            if (84...89).contains(q) { u += 0.5 }
            if (13...15).contains(hour) && q % 2 == 0 { u += 0.5 }
            usage[s] = u
            spots[s] = spot(hour, day)
        }
        var setup = PriceSetup()
        setup.supplierOrePerKWh = 5.0
        let pricer = Pricer(setup)
        let price: (Slot) -> Double? = { s in spots[s].map { pricer.total(spotPerMWh: $0, at: s) } }
        let to = Time.addDays(days, to: from)
        let found = SlowCharges.find(usage: { usage[$0] }, price: price, from: from, to: to, kW: chargeKW)
        var out = ""
        for s in found {
            out += String(format: "%ld %ld %.4f %.4f %ld %.4f\n", s.start, s.end, s.kWh, s.cost, s.bestStart, s.bestCost)
        }
        let n = SlowCharges.meterDays(usage: { usage[$0] }, from: from, to: to)
        let cost = found.reduce(0) { $0 + $1.cost }
        let up = ChargerUpgrade.of(price: price, nowKW: chargeKW, carLimitKW: nil, sessions: found, cost: cost, days: n)!
        out += String(format: "%ld %ld %.4f\n", up.charges, up.days, up.cost)
        for o in up.options {
            out += String(format: "%.1f %.1f %.4f %.4f\n", o.kW, o.effectiveKW, o.cost, up.perYear(o))
        }
        print(out, terminator: "")
    }
}
