import SwiftUI

// MARK: - Cars on the Plan tab

/// Your cars at the top of Plan: battery, range and the next cheapest charge.
struct CarsSection: View {
    @EnvironmentObject private var store: DataStore
    @EnvironmentObject private var garage: Garage
    @State private var adding = false
    let now: Date

    var body: some View {
        VStack(spacing: 12) {
            ForEach(garage.cars) { car in
                NavigationLink(value: car.id) {
                    CarCard(car: car, plan: Planner.plan(car.charge, store: store, now: now))
                }
                .buttonStyle(.plain)
            }
            if garage.cars.isEmpty {
                Card {
                    HStack(spacing: 14) {
                        Image(systemName: "car.side.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                            .frame(width: 52, height: 52)
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add your electric car").font(.headline)
                            Text("See the exact price of every charge and the cheapest time to plug in.")
                                .font(.subheadline)
                                .foregroundStyle(Color.muted)
                        }
                    }
                    Button { adding = true } label: {
                        Label("Add a car", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
        }
        .sheet(isPresented: $adding) { CarEditor(car: nil) }
    }
}

struct CarCard: View {
    let car: Car
    let plan: Plan?
    @ObservedObject private var links = LinkStore.shared

    var body: some View {
        Card {
            HStack(spacing: 14) {
                CarBadge(car: car, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(car.name).font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Color.muted)
                    }
                    BatteryBar(percent: car.batteryPercent, target: car.targetPercent, color: car.color)
                    Text("\(Int(car.batteryPercent)) % · about \(Int(car.rangeNow)) km left")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.muted)
                }
            }
            if let plan {
                Divider()
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("To \(Int(car.targetPercent)) % by \(String(format: "%02d:%02d", car.readyBy / 60, car.readyBy % 60))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.muted)
                            .textCase(.uppercase)
                        Text(plan.startsNow ? "Charge now"
                             : car.evcc != nil && links.evcc != nil ? "Plug in, evcc starts \(Format.time(plan.start))"
                             : "Plug in, start \(Format.time(plan.start))")
                            .font(.title3.weight(.bold).monospacedDigit())
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Format.kr(plan.cost)).font(.title3.weight(.semibold).monospacedDigit())
                        if plan.saving >= 0.5 { SavingBadge(amount: plan.saving) }
                    }
                }
            } else if car.batteryPercent >= car.targetPercent {
                Label("Charged to \(Int(car.targetPercent)) %, nothing to do", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.saving.ink)
            }
        }
    }
}

struct CarBadge: View {
    let car: Car
    var size: CGFloat = 52
    var body: some View {
        Image(systemName: "car.side.fill")
            .font(.system(size: size * 0.42))
            .foregroundStyle(car.colorIndex == 3 ? Color.gray : car.color)
            .frame(width: size, height: size)
            .background(car.color.opacity(car.colorIndex == 3 ? 0.35 : 0.14), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Battery level with a tick at the target.
struct BatteryBar: View {
    let percent: Double
    let target: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(percent < 20 ? Level.expensive.color.gradient : Level.cheap.color.gradient)
                    .frame(width: geo.size.width * min(1, max(0.02, percent / 100)))
                Rectangle()
                    .fill(Color.primary.opacity(0.5))
                    .frame(width: 2, height: geo.size.height + 4)
                    .offset(x: geo.size.width * target / 100 - 1)
            }
        }
        .frame(height: 10)
        .accessibilityElement()
        .accessibilityLabel("Battery \(Int(percent)) percent, target \(Int(target)) percent")
    }
}

// MARK: - Car detail

struct CarDetailView: View {
    let carID: UUID
    @EnvironmentObject private var store: DataStore
    @EnvironmentObject private var garage: Garage
    @ObservedObject private var links = LinkStore.shared
    @State private var evccPlan: EvccPlan?
    @State private var evccError: String?
    @State private var days = 30
    @State private var stats: CarStats?
    @State private var editing = false
    @State private var reminder: Date?
    @State private var showAllSessions = false
    @State private var connecting = false
    @State private var carMessage: String?
    @State private var sending = false

    private var car: Car? { garage.cars.first { $0.id == carID } }

    var body: some View {
        if let car {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    batteryCard(car)
                    TimelineView(.everyMinute) { context in planCard(car, now: context.date) }
                    costCard(car).id("cost")
                    if let s = stats, let up = Analysis.upgrade(store, car: car, stats: s) { fasterChargerCard(up, stats: s) }
                    sessionsCard(car).id("sessions")
                    specsCard(car)
                }
                .padding(.top, 8)
                .page()
            }
            .background(Color(.systemGroupedBackground))
            .modifier(DemoScroll(proxy: proxy))
            }
            .navigationTitle(car.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = true } }
            }
            .sheet(isPresented: $editing) { CarEditor(car: car) }
            .sheet(isPresented: $connecting) { TeslaConnectView(carID: car.id) }
            .task(id: car.vin) {
                guard car.vin != nil, !Demo.isOn else { return }
                carMessage = await CarSync.readBattery(car, garage: garage)
            }
            .task(id: "\(days)-\(store.revision)-\(garage.assignments.count)-\(car.chargingEfficiency)-\(car.kWhPer100km)-\(links.evcc?.sessions.count ?? 0)") {
                let exact = (links.evcc?.sessions ?? []).compactMap { EvccCharges.session($0, usage: { store.usage[$0] }, price: { store.price($0) }) }
                stats = Analysis.stats(store, garage: garage, car: car, days: days, exact: exact)
            }
            .task(id: car.sentStart) {
                if car.evcc != nil, car.sentStart != nil { evccPlan = await links.plan(for: car, store: store, now: Demo.now(.now)) }
            }
            .task { reminder = await Planner.pendingReminders()["plan-\(car.id)"] }
        } else {
            EmptyNote(symbol: "car", title: "Car removed", text: "This car is no longer in your list.")
        }
    }

    private func binding(_ key: WritableKeyPath<Car, Double>) -> Binding<Double> {
        Binding(get: { car?[keyPath: key] ?? 0 },
                set: { v in
                    guard var c = car else { return }
                    c[keyPath: key] = v
                    if key == \Car.batteryPercent { c.batteryUpdated = .now }
                    garage.update(c)
                })
    }

    // MARK: Battery

    private func batteryCard(_ car: Car) -> some View {
        Card {
            HStack(spacing: 14) {
                CarBadge(car: car, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(car.make + " " + car.model).font(.subheadline).foregroundStyle(Color.muted)
                    AdaptiveStack(spacing: 6) {
                        Text("\(Int(car.batteryPercent)) %")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                            .contentTransition(.numericText())
                        Text("≈ \(Int(car.rangeNow)) km").font(.title3.weight(.semibold)).foregroundStyle(Color.muted)
                    }
                }
            }
            BatteryBar(percent: car.batteryPercent, target: car.targetPercent, color: car.color)
            if let lp = links.loadpoint(for: car), car.evcc?.hasPrefix("loadpoint:") == false, (lp.vehicleSoc ?? 0) > 0 {
                Label(car.batteryUpdated.map { String(localized: "From evcc, \($0.formatted(.relative(presentation: .named)))") } ?? String(localized: "From evcc"),
                      systemImage: "ev.charger")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            } else if car.vin != nil {
                HStack {
                    Button { connecting = true } label: {
                        Label(car.batteryUpdated.map { String(localized: "From the car, \($0.formatted(.relative(presentation: .named)))") }
                              ?? String(localized: "From the car"), systemImage: "antenna.radiowaves.left.and.right")
                            .font(.caption)
                    }
                    .foregroundStyle(Color.muted)
                    .accessibilityHint("Tesla connection")
                    Spacer()
                    Button {
                        Task { carMessage = await CarSync.readBattery(car, garage: garage) }
                    } label: { Image(systemName: "arrow.clockwise") }
                    .accessibilityLabel("Read the battery from the car")
                }
                if let carMessage { Text(carMessage).font(.caption).foregroundStyle(Color.orange.ink) }
            } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Battery now").font(.subheadline.weight(.semibold))
                Slider(value: binding(\.batteryPercent), in: 0...100, step: 1)
                    .accessibilityLabel("Battery now")
                Text(car.batteryUpdated.map { String(localized: "Updated \($0.formatted(.relative(presentation: .named))). Set it to what the car shows.") }
                     ?? String(localized: "Set it to what the car shows."))
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            }
        }
    }

    // MARK: Plan

    @ViewBuilder private func planCard(_ car: Car, now: Date) -> some View {
        let kWh = car.gridKWh(from: car.batteryPercent, to: car.targetPercent)
        let plan = kWh > 0.05 ? Planner.plan(car.charge, store: store, now: now) : nil
        Card {
            CardTitle(title: "Next charge", symbol: "bolt.car.fill", info: Explain.carCharge)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Charge to").font(.subheadline)
                    Spacer()
                    Text("\(Int(car.targetPercent)) %").font(.subheadline.weight(.semibold).monospacedDigit())
                }
                Slider(value: binding(\.targetPercent), in: 50...100, step: 5).accessibilityLabel("Charge to")
                HStack {
                    Text("Ready by").font(.subheadline)
                    Spacer()
                    DatePicker("Ready by", selection: readyBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .environment(\.timeZone, Time.zone)
                        .environment(\.locale, Locale(identifier: "en_DK"))
                }
            }
            if kWh <= 0.05 {
                Label("Already at \(Int(car.targetPercent)) %. Nothing to charge.", systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.saving.ink)
            } else {
                HStack {
                    Stat(value: Format.kWh(kWh), label: "From the wall")
                    Stat(value: Format.duration(minutes: car.minutes(forGridKWh: kWh)), label: "At \(Format.kW(car.chargeKW))")
                    Stat(value: "+\(Int(car.km(fromGridKWh: kWh))) km", label: "Range added")
                }
                if let plan {
                    Divider()
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(plan.startsNow ? "Start now · done \(Format.time(plan.end))" : "Start \(Time.date(plan.start).relativeDay) · done \(Format.time(plan.end))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.muted)
                                .textCase(.uppercase)
                            Text(Format.time(plan.start))
                                .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            if plan.saving >= 0.05 { SavingBadge(amount: plan.saving) }
                            Text(Format.kr(plan.cost)).font(.title3.weight(.semibold).monospacedDigit())
                            if let n = plan.nowCost, plan.saving >= 0.05 {
                                Text("instead of \(Format.kr(n)) now").font(.caption).foregroundStyle(Color.muted)
                            }
                        }
                    }
                    PlanStrip(plan: plan)
                    if car.evcc != nil, links.evcc != nil {
                        evccButton(car, plan: plan, now: now)
                    } else if let vin = car.vin {
                        sendButton(car, vin: vin, plan: plan)
                    } else {
                    Text(instructions(car, plan))
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if car.make == "Tesla" {
                        Button { connecting = true } label: {
                            Label("Connect the car to do this for you", systemImage: "link").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    }
                    if car.vin == nil, car.evcc == nil || links.evcc == nil, !plan.startsNow {
                        if let reminder, abs(reminder.timeIntervalSince(Time.date(plan.start))) < 60 {
                            Button { Planner.cancel(car.charge); self.reminder = nil } label: {
                                Label("Reminder at \(Format.time(reminder))", systemImage: "bell.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(Theme.saving)
                        } else {
                            Button {
                                Task {
                                    if await Planner.remind(plan) { Haptics.success() }
                                    reminder = await Planner.pendingReminders()["plan-\(car.id)"]
                                }
                            } label: {
                                Label("Remind me at \(Format.time(plan.start))", systemImage: "bell").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    Text("Not enough prices known yet to fit this charge in before \(String(format: "%02d:%02d", car.readyBy / 60, car.readyBy % 60)). Tomorrow's prices come around 13:00.")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
            }
        }
    }

    /// Sends the goal to evcc (charge to the target by the ready time). evcc picks the quarters with the price it has;
    /// Strøm+ reads its plan back and prices it, so a plan made with the wrong price shows.
    @ViewBuilder private func evccButton(_ car: Car, plan: Plan, now: Date) -> some View {
        let deadline = Planner.deadline(readyBy: car.readyBy, minutes: car.charge.minutes, now: now)
        let sent = car.sentStart.map { abs($0.timeIntervalSince(deadline)) < 60 } ?? false
        let target = Int(car.targetPercent)
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Task {
                    sending = true; evccError = nil
                    do {
                        try await links.send(car, readyBy: deadline)
                        var c = car
                        c.sentStart = deadline
                        garage.update(c)
                        evccPlan = await links.plan(for: c, store: store, now: now)
                        Haptics.success()
                    } catch { evccError = error.localizedDescription }
                    sending = false
                }
            } label: {
                Label(sent ? "Sent to evcc: \(target) % by \(Format.time(deadline))" : "Send to evcc: \(target) % by \(Format.time(deadline))",
                      systemImage: sent ? "checkmark.circle.fill" : "paperplane.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(sent ? Theme.saving : .accentColor)
            .disabled(sending)
            .overlay { if sending { ProgressView() } }
            if sent, let p = evccPlan, let s = p.start, let e = p.end, let cost = p.cost(kWh: car.charge.kWh, kW: car.chargeKW, price: { store.price($0) }) {
                Text("evcc will charge \(Format.time(s))–\(Format.time(e)): \(Format.kr(cost))").font(.caption).foregroundStyle(Color.muted)
                if cost - plan.cost >= 0.5 {
                    Text("That's \(Format.kr(cost - plan.cost)) more than Strøm+'s plan. Set up your price in evcc under Settings.").font(.caption).foregroundStyle(.orange)
                }
            } else {
                Text("evcc picks the cheapest quarters itself and starts the charger.").font(.caption).foregroundStyle(Color.muted)
            }
            if let mode = links.loadpoint(for: car)?.mode, mode == "now" || mode == "off" {
                Text("evcc is set to \(mode == "now" ? String(localized: "Fast") : String(localized: "Off")), so it won't wait for the plan. Switch it to Solar or Min+Solar.")
                    .font(.caption).foregroundStyle(Color.orange.ink)
            }
            if let evccError { Text(evccError).font(.caption).foregroundStyle(Color.orange.ink) }
        }
    }

    /// Sends the plan to a connected car: charge limit and a one-time charging schedule.
    @ViewBuilder private func sendButton(_ car: Car, vin: String, plan: Plan) -> some View {
        let sent = car.sentStart.map { abs($0.timeIntervalSince(Time.date(plan.start))) < 60 } ?? false
        VStack(spacing: 6) {
            Button {
                Task {
                    sending = true; carMessage = nil
                    do {
                        try await TeslaLink.shared.send(vin: vin, start: Time.date(plan.start), end: Time.date(plan.end),
                                                        limit: Int(car.targetPercent))
                        var c = car
                        c.sentStart = Time.date(plan.start)
                        garage.update(c)
                        Haptics.success()
                    } catch { carMessage = error.localizedDescription }
                    sending = false
                }
            } label: {
                Label(sent ? "Sent to the car: \(Format.time(plan.start))–\(Format.time(plan.end))"
                           : "Send to the car: charge \(Format.time(plan.start))–\(Format.time(plan.end))",
                      systemImage: sent ? "checkmark.circle.fill" : "paperplane.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(sent ? Theme.saving : .accentColor)
            .disabled(sending)
            .overlay { if sending { ProgressView() } }
            Text(sending ? "Waking the car and sending… up to a minute." : "Sets the charge limit to \(Int(car.targetPercent)) % and a one-time charging schedule in the car.")
                .font(.caption)
                .foregroundStyle(Color.muted)
            if let carMessage { Text(carMessage).font(.caption).foregroundStyle(Color.orange.ink) }
        }
    }

    private var readyBinding: Binding<Date> {
        Binding(get: {
            let r = car?.readyBy ?? 420
            return Time.calendar.date(bySettingHour: r / 60 % 24, minute: r % 60, second: 0, of: .now) ?? .now
        }, set: { d in
            guard var c = car else { return }
            let parts = Time.calendar.dateComponents([.hour, .minute], from: d)
            c.readyBy = (parts.hour ?? 7) * 60 + (parts.minute ?? 0)
            garage.update(c)
        })
    }

    private func instructions(_ car: Car, _ plan: Plan) -> String {
        let t = Format.time(plan.start)
        switch car.make {
        case "Tesla": return String(localized: "In the Tesla app: Charging → Schedule → Scheduled charging → start at \(t). Set the charge limit to \(Int(car.targetPercent)) %.")
        default: return String(localized: "Set a charging start of \(t) in the car's app or on your charger, with the limit at \(Int(car.targetPercent)) %.")
        }
    }

    // MARK: Cost

    @ViewBuilder private func costCard(_ car: Car) -> some View {
        Card {
            HStack {
                CardTitle(title: "Charging at home", symbol: "house.fill", info: Explain.carCost)
                Spacer()
                Picker("Period", selection: $days) {
                    Text("30 d").tag(30)
                    Text("12 mo").tag(365)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            if let s = stats, s.kWh > 0 {
                AdaptiveStack(spacing: 6) {
                    Text(Format.krWhole(s.cost))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                    Text("for \(s.sessions.count) charges").font(.headline).foregroundStyle(Color.muted)
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14) {
                    Stat(value: Format.kWh(s.kWh), label: "Energy from the wall")
                    if let p = s.price { Stat(value: Format.perKWh(p), label: "Average price") }
                    Stat(value: "≈ \(Format.number(s.km)) km", label: "Driving it gives")
                    if let per = s.per100km { Stat(value: Format.kr(per), label: "Per 100 km") }
                }
                let petrol = s.km / 100 * garage.petrolLitres * garage.petrolPrice
                if petrol > s.cost {
                    Divider()
                    Label {
                        Text("A petrol car (\(Format.number(garage.petrolLitres, digits: 1)) L/100 km at \(Format.kr(garage.petrolPrice))/L) would have cost **\(Format.krWhole(petrol))**. You saved **\(Format.krWhole(petrol - s.cost))**.")
                    } icon: {
                        Image(systemName: "fuelpump.slash.fill").foregroundStyle(Theme.saving.ink)
                    }
                    .font(.subheadline)
                }
                if s.saving >= 5 {
                    Label {
                        Text("Charging at the best times would have cost \(Format.krWhole(s.bestCost)): **\(Format.krWhole(s.saving)) less**.")
                    } icon: {
                        Image(systemName: "clock.arrow.circlepath").foregroundStyle(Level.normal.ink)
                    }
                    .font(.subheadline)
                }
            } else if stats != nil {
                Text(store.hasToken ? "No home charges found in your meter data for this period." : "Connect Eloverblik in Settings to see what each charge cost.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Faster charger

    /// What the same charges would have cost with an 11 or 22 kW charger, for a car on a slower one.
    private func fasterChargerCard(_ up: ChargerUpgrade, stats s: CarStats) -> some View {
        Card {
            CardTitle(title: "A faster charger", symbol: "ev.charger.fill", info: Explain.fasterCharger)
            let minutes = s.sessions.reduce(0) { $0 + $1.minutes } / max(1, s.sessions.count)
            Text("You charge at \(kw(up.nowKW)), so a charge takes about \(Format.duration(minutes: minutes)) and pays the dear hours too.")
                .font(.subheadline)
                .foregroundStyle(Color.muted)
            ForEach(up.options, id: \.self) { o in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(kw(o.kW)) charger").font(.headline)
                        if o.limited {
                            Text("Your car takes at most \(kw(o.effectiveKW))").font(.caption).foregroundStyle(Color.muted)
                        } else if up.carLimitKW == nil && o.kW > 11 {
                            Text("If your car takes \(kw(o.kW))").font(.caption).foregroundStyle(Color.muted)
                        }
                    }
                    Spacer()
                    Text("≈ \(Format.krWhole(up.perYear(o))) less a year")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.saving.ink)
                        .multilineTextAlignment(.trailing)
                }
            }
            if let limit = up.carLimitKW, limit < 22, !up.options.contains(where: { $0.kW > 11 }) {
                Text("A 22 kW charger saves no more: your car takes at most \(kw(limit)).")
                    .font(.caption)
                    .foregroundStyle(Color.muted)
            }
            Text("From your \(up.charges) charges in \(up.days) days, each put in the cheapest 15-minute slots of the hours it charged. Charging losses and the charger's price are not counted.")
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
    }

    /// A charger size as people say it: 11 kW, 7,4 kW.
    private func kw(_ v: Double) -> String { Format.number(v, digits: v.rounded() == v ? 0 : 1) + "\u{00A0}kW" }

    // MARK: Sessions

    @ViewBuilder private func sessionsCard(_ car: Car) -> some View {
        if let s = stats, !s.sessions.isEmpty {
            let shown = Array(s.sessions.prefix(showAllSessions ? 60 : 5))
            Card {
                CardTitle(title: "Every charge", subtitle: "Exact price from your meter and the price per 15 minutes.", info: Explain.carSessions)
                ForEach(shown) { x in
                    SessionRow(session: x, car: car)
                    if x != shown.last { Divider() }
                }
                if s.sessions.count > 5 {
                    Button(showAllSessions ? "Show fewer" : "Show all \(s.sessions.count)") {
                        withAnimation { showAllSessions.toggle() }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
        }
    }

    // MARK: Specs

    private func specsCard(_ car: Car) -> some View {
        Card {
            CardTitle(title: "About this car", symbol: "info.circle")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                spec("Battery", String(localized: "\(Format.kWh(car.batteryKWh)) usable"))
                spec("Range", String(localized: "≈ \(Int(car.range)) km on a full battery"))
                spec("Uses", String(localized: "\(Format.number(car.kWhPer100km, digits: 1)) kWh per 100 km"))
                spec("Charges at", String(localized: "\(Format.kW(car.chargeKW)) at home"))
                spec("0 → 100 %", Format.duration(minutes: car.minutes(forGridKWh: car.gridKWh(from: 0, to: 100))))
                spec("Charging loss", Format.percent(1 - car.chargingEfficiency))
                spec("Full charge now", Format.kr(car.gridKWh(from: 0, to: 100) * (store.price(Time.slot(.now)) ?? 0)))
            }
            Text("Typical figures for this model. Tap Edit to match your car.")
                .font(.caption)
                .foregroundStyle(Color.muted)
        }
    }

    private func spec(_ label: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(label).font(.subheadline).foregroundStyle(Color.muted)
            Text(value).font(.subheadline.weight(.medium).monospacedDigit())
        }
    }
}

struct SessionRow: View {
    let session: ChargeSession
    let car: Car
    @EnvironmentObject private var garage: Garage

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(Format.shortDay(Time.date(session.start))) · \(Format.span(session.start, session.end))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    if session.exact {
                        Image(systemName: "ev.charger").font(.caption).foregroundStyle(Color.muted).accessibilityLabel("Measured by the charger")
                    }
                }
                Text("\(Format.kWh(session.kWh)) · \(Format.perKWh(session.price)) · +\(Int(car.km(fromGridKWh: session.kWh))) km")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.muted)
                if session.saving >= max(2, session.cost * 0.05) {
                    Text("From \(Format.time(session.bestStart)) it would have been \(Format.kr(session.bestCost))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Level.normal.ink)
                } else {
                    Text("Well timed").font(.caption.weight(.medium)).foregroundStyle(Theme.saving.ink)
                }
            }
            Spacer(minLength: 0)
            Text(Format.kr(session.cost)).font(.headline.monospacedDigit())
        }
        .contextMenu {
            if garage.cars.count > 1 {
                ForEach(garage.cars) { c in
                    Button { garage.assignments[session.start] = c.id } label: { Label("This was \(c.name)", systemImage: "car.fill") }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Editor

struct CarEditor: View {
    let car: Car?
    @EnvironmentObject private var garage: Garage
    @ObservedObject private var links = LinkStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Car(from: EVModel.catalog[0])
    @State private var modelID = EVModel.catalog[0].id
    @State private var homeChargerKW = 11.0
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Model", selection: $modelID) {
                        ForEach(EVModel.catalog) { Text($0.id).tag($0.id) }
                        Text("Other car").tag("custom")
                    }
                    .onChange(of: modelID) { _, id in
                        guard let m = EVModel.catalog.first(where: { $0.id == id }) else { return }
                        let keep = draft
                        draft = Car(from: m, homeChargerKW: homeChargerKW)
                        draft.id = keep.id
                        draft.colorIndex = keep.colorIndex
                        draft.batteryPercent = keep.batteryPercent
                        draft.targetPercent = keep.targetPercent
                        draft.readyBy = keep.readyBy
                    }
                    TextField("Name", text: $draft.name)
                    HStack(spacing: 12) {
                        ForEach(Car.colors.indices, id: \.self) { i in
                            Circle()
                                .fill(Car.colors[i])
                                .overlay(Circle().strokeBorder(Color.primary.opacity(draft.colorIndex == i ? 0.8 : 0.15), lineWidth: draft.colorIndex == i ? 3 : 1))
                                .frame(width: 30, height: 30)
                                .onTapGesture { draft.colorIndex = i }
                                .accessibilityLabel("Colour \(i + 1)")
                        }
                    }
                    .padding(.vertical, 4)
                } header: { Group {
                    Text("Car")
                }.foregroundStyle(Color.muted) }
                if let state = links.evcc?.state {
                    Section {
                        Picker("Charges with evcc", selection: $draft.evcc) {
                            Text("Not with evcc").tag(String?.none)
                            ForEach(state.vehicles, id: \.name) { v in Text(v.title).tag(String?.some(v.name)) }
                            ForEach(state.loadpoints, id: \.id) { lp in
                                Text("\(lp.title.isEmpty ? String(localized: "Charger") : lp.title) (any car)").tag(String?.some("loadpoint:\(lp.id)"))
                            }
                        }
                    }
                }
                Section {
                    if modelID == "custom" {
                        TextField("Make", text: $draft.make)
                        TextField("Model", text: $draft.model)
                    }
                    number("Usable battery", $draft.batteryKWh, unit: "kWh", range: 10...200, step: 0.5)
                    number("Uses", $draft.kWhPer100km, unit: "kWh/100 km", range: 8...35, step: 0.5)
                    number("Charges at", $draft.chargeKW, unit: "kW", range: 1.4...22, step: 0.1)
                    Stepper(value: $draft.chargingEfficiency, in: 0.75...0.98, step: 0.01) {
                        LabeledContent("Charging loss", value: Format.percent(1 - draft.chargingEfficiency))
                    }
                } header: { Group {
                    Text("Figures")
                }.foregroundStyle(Color.muted) } footer: { Group {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Filled in with typical figures for the model. \"Charges at\" is the lower of what the car and your home charger can do (11 kW for most cars on a three-phase charger). About 10 % is lost as heat while charging.")
                        Text("Charging from a normal socket? Set 1.4–2.3 kW, and Strøm+ looks for long, steady charges in your meter data instead.")
                    }
                }.foregroundStyle(Color.muted) }
                if car != nil {
                    Section {
                        Button("Remove car", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(car == nil ? "Add a car" : "Edit car")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { draft.name = draft.model }
                        garage.update(draft)
                        dismiss()
                    }
                }
            }
            .confirmationDialog("Remove \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let car { garage.remove(car) }
                    dismiss()
                }
            }
            .onAppear {
                if let car {
                    draft = car
                    modelID = EVModel.catalog.first { $0.make == car.make && $0.model == car.model }?.id ?? "custom"
                } else {
                    draft.colorIndex = garage.cars.count % Car.colors.count
                }
            }
        }
    }

    private func number(_ label: String, _ value: Binding<Double>, unit: String, range: ClosedRange<Double>, step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            LabeledContent(label, value: Format.number(value.wrappedValue, digits: 1) + " " + unit)
        }
    }
}
