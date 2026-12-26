import Foundation
import SwiftUI

/// Typical figures for common EVs. Usable battery, real-world use and the car's AC charging limit.
struct EVModel: Hashable, Identifiable {
    var make: String
    var model: String
    var batteryKWh: Double
    var kWhPer100km: Double
    var acKW: Double
    var id: String { make + " " + model }

    static let catalog: [EVModel] = [
        EVModel(make: "Tesla", model: "Model Y Long Range", batteryKWh: 75, kWhPer100km: 17, acKW: 11),
        EVModel(make: "Tesla", model: "Model Y RWD", batteryKWh: 57.5, kWhPer100km: 15.5, acKW: 11),
        EVModel(make: "Tesla", model: "Model 3 Long Range", batteryKWh: 75, kWhPer100km: 15.5, acKW: 11),
        EVModel(make: "Tesla", model: "Model 3 RWD", batteryKWh: 57.5, kWhPer100km: 14.5, acKW: 11),
        EVModel(make: "Volkswagen", model: "ID.4 Pro (77 kWh)", batteryKWh: 77, kWhPer100km: 18.5, acKW: 11),
        EVModel(make: "Volkswagen", model: "ID.3 Pro (58 kWh)", batteryKWh: 58, kWhPer100km: 16, acKW: 11),
        EVModel(make: "Skoda", model: "Enyaq 85", batteryKWh: 77, kWhPer100km: 18, acKW: 11),
        EVModel(make: "Cupra", model: "Born (58 kWh)", batteryKWh: 58, kWhPer100km: 16, acKW: 11),
        EVModel(make: "Audi", model: "Q4 e-tron 40", batteryKWh: 77, kWhPer100km: 18.5, acKW: 11),
        EVModel(make: "Kia", model: "EV6 (77 kWh)", batteryKWh: 77.4, kWhPer100km: 18, acKW: 11),
        EVModel(make: "Hyundai", model: "Ioniq 5 (77 kWh)", batteryKWh: 74, kWhPer100km: 18, acKW: 11),
        EVModel(make: "Polestar", model: "2 Long Range", batteryKWh: 79, kWhPer100km: 18.5, acKW: 11),
        EVModel(make: "Volvo", model: "EX30 Extended Range", batteryKWh: 64, kWhPer100km: 17, acKW: 11),
        EVModel(make: "BMW", model: "i4 eDrive40", batteryKWh: 80.7, kWhPer100km: 17.5, acKW: 11),
        EVModel(make: "Mercedes", model: "EQA 250", batteryKWh: 66.5, kWhPer100km: 17.5, acKW: 11),
        EVModel(make: "MG", model: "MG4 Long Range", batteryKWh: 61.7, kWhPer100km: 16.5, acKW: 11),
        EVModel(make: "BYD", model: "Atto 3", batteryKWh: 60.5, kWhPer100km: 17, acKW: 11),
        EVModel(make: "Renault", model: "Megane E-Tech (60 kWh)", batteryKWh: 60, kWhPer100km: 16, acKW: 22),
        EVModel(make: "Ford", model: "Mustang Mach-E Extended", batteryKWh: 91, kWhPer100km: 20, acKW: 11),
        EVModel(make: "Toyota", model: "bZ4X", batteryKWh: 64, kWhPer100km: 18, acKW: 11),
        EVModel(make: "Nissan", model: "Leaf (40 kWh)", batteryKWh: 39, kWhPer100km: 16, acKW: 6.6),
        EVModel(make: "Peugeot", model: "e-208 (50 kWh)", batteryKWh: 46.3, kWhPer100km: 15, acKW: 7.4),
    ]
}

/// One of your cars.
struct Car: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var make: String
    var model: String
    /// Usable battery.
    var batteryKWh: Double
    /// Energy the car uses to drive 100 km (from the battery).
    var kWhPer100km: Double
    /// What the car takes from your charger: the lower of the car's and the charger's limit.
    var chargeKW: Double
    /// Share of the energy from the wall that ends up in the battery.
    var chargingEfficiency: Double = 0.9
    var colorIndex = 0
    /// Last known state of charge, typed in or read from the car.
    var batteryPercent: Double = 50
    var batteryUpdated: Date?
    var targetPercent: Double = 80
    /// Minutes after midnight the car should be ready.
    var readyBy: Int = 7 * 60
    /// Set when the car is connected through Tesla's API: battery read from the car, plans sent to it.
    var vin: String?
    /// The start of the last charging time sent to the car (for evcc: the ready-by time sent).
    var sentStart: Date?
    /// The car's name in evcc, or "loadpoint:N" for a charger without a known car. Plans go to evcc.
    var evcc: String?

    static let colors: [Color] = [
        Color(red: 0.85, green: 0.16, blue: 0.20), Color(red: 0.20, green: 0.42, blue: 0.85),
        Color(red: 0.25, green: 0.25, blue: 0.28), Color(red: 0.92, green: 0.92, blue: 0.94),
        Color(red: 0.55, green: 0.57, blue: 0.60), Color(red: 0.12, green: 0.55, blue: 0.40),
    ]
    var color: Color { Car.colors[colorIndex % Car.colors.count] }

    init(from model: EVModel, homeChargerKW: Double = 11) {
        name = model.model
        make = model.make
        self.model = model.model
        batteryKWh = model.batteryKWh
        kWhPer100km = model.kWhPer100km
        chargeKW = min(model.acKW, homeChargerKW)
    }

    init(name: String, make: String, model: String, batteryKWh: Double, kWhPer100km: Double, chargeKW: Double) {
        self.name = name
        self.make = make
        self.model = model
        self.batteryKWh = batteryKWh
        self.kWhPer100km = kWhPer100km
        self.chargeKW = chargeKW
    }

    // MARK: - Figures

    /// km on a full battery.
    var range: Double { batteryKWh / kWhPer100km * 100 }
    /// km left at the last known level.
    var rangeNow: Double { range * batteryPercent / 100 }
    /// kWh from the wall to go from `from` % to `to` %.
    func gridKWh(from: Double, to: Double) -> Double {
        max(0, batteryKWh * (to - from) / 100 / chargingEfficiency)
    }
    /// km of driving bought with `kWh` from the wall.
    func km(fromGridKWh kWh: Double) -> Double { kWh * chargingEfficiency / kWhPer100km * 100 }
    /// Charging time in minutes for `kWh` from the wall.
    func minutes(forGridKWh kWh: Double) -> Int { Int((kWh / max(0.5, chargeKW) * 60).rounded(.up)) }

    /// The run to plan: from the current level to the target, ready by the set time.
    var charge: Appliance {
        let kWh = gridKWh(from: batteryPercent, to: targetPercent)
        return Appliance(id: id, name: name, symbol: "car.fill", minutes: max(15, minutes(forGridKWh: kWh)),
                         kWh: max(0.1, kWh), readyBy: readyBy, runsPerWeek: 3)
    }
}

/// Your cars, the price assumptions for comparisons, and which car each detected charge belongs to.
@MainActor
final class Garage: ObservableObject {
    static let shared = Garage()

    @Published var cars: [Car] { didSet { save() } }
    /// Which car a charge (by its start slot) belongs to, when there is more than one car.
    @Published var assignments: [Int: UUID] { didSet { save() } }
    /// For the comparison with a petrol car: kr per litre and litres per 100 km.
    @Published var petrolPrice: Double { didSet { UserDefaults.standard.set(petrolPrice, forKey: "petrol.price") } }
    @Published var petrolLitres: Double { didSet { UserDefaults.standard.set(petrolLitres, forKey: "petrol.litres") } }

    private init() {
        let d = UserDefaults.standard
        cars = (d.data(forKey: "cars")).flatMap { try? JSONDecoder().decode([Car].self, from: $0) } ?? []
        assignments = (d.data(forKey: "car.assignments")).flatMap { try? JSONDecoder().decode([Int: UUID].self, from: $0) } ?? [:]
        petrolPrice = d.object(forKey: "petrol.price") as? Double ?? 17
        petrolLitres = d.object(forKey: "petrol.litres") as? Double ?? 6.0
        if Demo.isOn { startDemo() }
    }

    /// A sample car for sample data; your own cars stay saved.
    func startDemo() {
        var car = Car(from: EVModel.catalog[0])
        car.name = "Model Y"
        car.batteryPercent = 42
        car.batteryUpdated = Date().addingTimeInterval(-3600)
        if Demo.smart {
            // Pictures of evcc: the sample car charges with evcc and its plan has been sent.
            car.evcc = "model_y"
            car.sentStart = Planner.deadline(readyBy: car.readyBy, minutes: car.charge.minutes, now: Demo.now(.now))
        }
        cars = [car]
        assignments = [:]
    }

    func stopDemo() {
        let d = UserDefaults.standard
        cars = (d.data(forKey: "cars")).flatMap { try? JSONDecoder().decode([Car].self, from: $0) } ?? []
        assignments = (d.data(forKey: "car.assignments")).flatMap { try? JSONDecoder().decode([Int: UUID].self, from: $0) } ?? [:]
    }

    private func save() {
        guard !Demo.isOn else { return }
        let d = UserDefaults.standard
        d.set(try? JSONEncoder().encode(cars), forKey: "cars")
        d.set(try? JSONEncoder().encode(assignments), forKey: "car.assignments")
    }

    func update(_ car: Car) {
        if let i = cars.firstIndex(where: { $0.id == car.id }) { cars[i] = car } else { cars.append(car) }
    }

    func remove(_ car: Car) {
        cars.removeAll { $0.id == car.id }
        assignments = assignments.filter { $0.value != car.id }
    }

    /// The car a charge belongs to: evcc's car for a charge evcc recorded, else the one it was assigned to, else the first car.
    func car(for session: ChargeSession) -> Car? {
        if session.exact, let c = cars.first(where: { c in
            guard let link = c.evcc else { return false }
            return link == session.vehicle || (session.vehicle == nil && link.hasPrefix("loadpoint:"))
        }) { return c }
        if let id = assignments[session.start], let car = cars.first(where: { $0.id == id }) { return car }
        return cars.first
    }
}

/// A home charge found in your meter data, priced per 15 minutes.
struct ChargeSession: Identifiable, Hashable {
    var start: Slot
    var end: Slot
    /// kWh from the wall, above what the house used anyway.
    var kWh: Double
    var cost: Double
    /// Same charge at the cheapest start within 12 hours.
    var bestStart: Slot
    var bestCost: Double
    /// The car's name in evcc, when evcc recorded this charge.
    var vehicle: String? = nil
    /// True when the kWh come from the charger itself (evcc), not worked out from the meter.
    var exact = false
    var id: Slot { start }
    var price: Double { kWh > 0 ? cost / kWh : 0 }
    var saving: Double { max(0, cost - bestCost) }
    var minutes: Int { (end - start) * 15 }
}

struct CarStats {
    var sessions: [ChargeSession] = []
    var kWh = 0.0
    var cost = 0.0
    var bestCost = 0.0
    var km = 0.0
    /// Days with meter data in the period.
    var days = 0
    var price: Double? { kWh > 0 ? cost / kWh : nil }
    var per100km: Double? { km > 0 ? cost / km * 100 : nil }
    var saving: Double { max(0, cost - bestCost) }
}

extension Analysis {
    /// Home charges in the meter data between two dates. Charges across midnight are joined.
    /// With `slowKW` (a car on a slow charger), long steady charges of about that power are found too.
    static func chargeSessions(_ store: DataStore, from: Date, to: Date, slowKW: Double? = nil) -> [ChargeSession] {
        var out: [ChargeSession] = []
        var day = Time.startOfDay(from)
        while day < to {
            let next = Time.addDays(1, to: day)
            let slots = Array(Time.slots(day, next))
            let use = slots.map { store.usage[$0] }
            defer { day = next }
            let known = use.compactMap { $0 }.sorted()
            guard known.count >= slots.count - 8 else { continue }
            let base = known[known.count / 5]
            for e in events(store, slots: slots, use: use, base: base) where e.kind == .car {
                let s = ChargeSession(start: e.start, end: e.end, kWh: e.kWh, cost: e.cost,
                                      bestStart: e.bestStart, bestCost: e.bestCost)
                if var last = out.last, s.start - last.end <= 1 {
                    last.end = s.end
                    last.kWh += s.kWh
                    last.cost += s.cost
                    last.bestCost += s.bestCost
                    out[out.count - 1] = last
                } else {
                    out.append(s)
                }
            }
        }
        guard let slowKW else { return out }
        let slow = SlowCharges.find(usage: { store.usage[$0] }, price: { store.price($0) }, from: from, to: to, kW: slowKW)
        return (slow + out.filter { f in !slow.contains { $0.start < f.end && f.start < $0.end } }).sorted { $0.start < $1.start }
    }

    /// `exact` are charges a charger recorded (evcc); they replace what the meter shows at the same time.
    static func stats(_ store: DataStore, garage: Garage, car: Car, days: Int, exact: [ChargeSession] = []) -> CarStats {
        let meterEnd = store.latestUsageDay.map { Time.addDays(1, to: $0) } ?? Time.startOfDay(.now)
        // The charger knows today's charges before the meter data arrives.
        let end = exact.isEmpty ? meterEnd : max(meterEnd, .now)
        let start = Time.addDays(-days, to: end)
        let inRange = exact.filter { $0.start >= Time.slot(start) && $0.start < Time.slot(end) }
        var s = CarStats()
        let slowKW = car.chargeKW < SlowCharges.slowKW ? car.chargeKW : nil
        s.sessions = EvccCharges.merge(chargeSessions(store, from: start, to: meterEnd, slowKW: slowKW), inRange)
            .filter { garage.car(for: $0)?.id == car.id }
        for x in s.sessions {
            s.kWh += x.kWh
            s.cost += x.cost
            s.bestCost += x.bestCost
        }
        s.km = car.km(fromGridKWh: s.kWh)
        s.days = SlowCharges.meterDays(usage: { store.usage[$0] }, from: start, to: meterEnd)
        return s
    }

    /// What the car's charges in `stats` would have cost with an 11 or 22 kW charger, if it charges slower now.
    static func upgrade(_ store: DataStore, car: Car, stats: CarStats) -> ChargerUpgrade? {
        let limit = EVModel.catalog.first { $0.make == car.make && $0.model == car.model }?.acKW
        return ChargerUpgrade.of(price: { store.price($0) }, nowKW: car.chargeKW, carLimitKW: limit,
                                 sessions: stats.sessions, cost: stats.cost, days: stats.days)
    }
}
