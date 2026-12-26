import Foundation

/// Plain-language explanations shown behind the ⓘ buttons.
enum Explain {
    static let priceNow = String(localized: """
    What 1 kWh costs you in this 15-minute slot, everything included: the power itself (spot price), \
    grid tariffs, elafgift, your supplier's add-on and 25 % VAT.

    1 kWh is about one dishwasher run, or 6 km in an electric car.

    "Cheap", "Normal" and "Expensive" compare this price with all known prices from now until tomorrow night: \
    the cheapest third is green, the dearest third is red.
    """)

    static let priceClock = String(localized: """
    The ring is a 24-hour clock of the coming day: noon at the top and midnight at the bottom, the way the sun goes. \
    Each ray is 15 minutes. Its length is the price of a kWh then, measured from zero: twice the price, twice the ray.

    The hand points at now. The yellow arc is daylight and the blue arc is night. The green wedge marks the cheapest hour \
    in the next 8 hours. Short grey stubs are hours whose prices aren't published yet.

    Touch a ray, or hold and slide round the ring, to read the price at another time.
    """)

    static let priceChart = String(localized: """
    Each bar is the full price of 1 kWh for one hour (or 15 minutes). Green bars are the cheapest third, red the dearest third.

    The dashed line is now. The green band is the cheapest hour in the next 8 hours, the same time the advice at the top points to.

    Prices for tomorrow are published around 13:00 every day.
    """)

    static let monthBill = String(localized: """
    "Used so far" is what the electricity you used this month has cost, from your meter readings (they arrive a day late).

    "Expected bill" continues your daily average to the end of the month and adds your fixed monthly fees \
    (grid subscription and supplier fee). It is an estimate; your real bill may differ a little.

    "A day vs last month" compares your average cost per day with last month's.
    """)

    static let usage = String(localized: """
    Every bar is split by when the power was used:

    • Green: in the cheapest third of that day's hours.
    • Amber: the middle third.
    • Red: the dearest third.

    Each day is compared with its own prices, so winter and summer are fair. \
    If you used power evenly around the clock, a third would be green. More green means a smaller bill for the same power.
    """)

    static let breakdown = String(localized: """
    Your electricity cost split into its parts:

    • Electricity: the market (spot) price of the power itself.
    • Grid & tax: your grid company's tariff, Energinet's tariffs and elafgift. The grid tariff is much higher 17–21.
    • Supplier: your electricity company's add-on per kWh.
    • Fixed fees: monthly subscriptions you pay whatever you use.

    All amounts include VAT.
    """)


    static let share = String(localized: """
    How much of your power you used in the cheapest third of each day's hours.

    Used evenly around the clock, that would be 33 %.

    The clock is your average day, noon at the top: a ray for each hour, as long as the power you use in it, \
    in the colour of what that hour usually costs. Long red rays are where the money goes.

    The words above it ("Good timing", "Room to improve") are about money: what your power cost compared with \
    spreading the same power evenly over each day. The dearest hours can cost three times the cheapest, \
    so a little power at the wrong time can outweigh a lot at the right time.

    The goal is what you would reach if the runs below started at their cheapest time.
    """)

    static let money = String(localized: """
    What a month of your power costs, three ways (fixed fees not included):

    • You now: what you actually paid.
    • Spread evenly: the same kWh spread evenly over each day's hours.
    • With the tips: if the car and machines below had started at the cheapest time within 12 hours.

    The difference between the first and last bar is the total of the tips.
    """)

    static let savings = String(localized: """
    Strøm+ finds the big runs in your meter data (car charging, washer, dryer, dishwasher) and works out \
    what each would have cost if it had started at the cheapest time within 12 hours.

    The difference, per month, is what you could save without using less power. \
    Cooking around dinner is left out, because it happens when you eat.

    "Always on" is shown separately: it only saves money if you find something to switch off.
    """)

    static let yourDay = String(localized: """
    Each square is one hour of one weekday. The darker it is, the more power you use then, on average.

    The strip on top is the usual price at that hour. Dark squares under red are the ones worth moving.
    """)

    static let bigLoads = String(localized: """
    Runs where you used at least 1.2 kW more than your always-on level, like charging the car or a dryer.

    "Better from" is the start time within 12 hours that would have been cheapest, and what the same run would have cost then.
    """)

    static let carCharge = String(localized: """
    Set the battery level the car shows now, how full you want it, and when you leave.

    Strøm+ works out the energy needed (including about 10 % lost as heat while charging), how long it takes at your \
    charging speed, and the cheapest start that is done in time, from the prices known so far.

    The price is exact for the prices known now. Tomorrow's prices come around 13:00, so check again in the afternoon.
    """)

    static let carCost = String(localized: """
    Charges are found in your meter data: long runs where the house uses several kW more than normal. \
    Each 15 minutes is priced at that quarter's full price, and only the extra power above your normal use is counted.

    "Driving it gives" turns the energy into km with the car's usage per 100 km. \
    The petrol comparison uses the price and litres per 100 km in Settings → Cars.
    """)

    static let fasterCharger = String(localized: """
    A slow charger, like a normal socket at 1.4–2.3 kW, needs most of the night for a charge, so it pays the dear evening hours too. \
    An 11 kW charger takes in the same kWh in a few hours, and those can be the cheapest ones.

    Strøm+ takes each charge from your meter data and works out what the same kWh would have cost in the cheapest \
    15-minute slots of the hours your car was charging. The real saving can be bigger, as the car is often plugged in longer.

    Not counted: the price of the charger and its installation, and charging losses. \
    Most cars take at most 11 kW from a home charger, and 22 kW needs a 3 × 32 A supply.
    """)

    static let carSessions = String(localized: """
    Each line is one charge at home: when it ran, how much energy it took from the wall, the average price you paid and what it cost.

    If the same charge would have been cheaper starting at another time within 12 hours, you see that time and the price it would have had.

    With more than one car, press and hold a charge to say which car it was.
    """)

    static let trend = String(localized: """
    Each bar is one day (or one week). Green is the part of the power used at that day's cheapest hours.

    The dashed line is 33 %: what using power evenly gives. Above it, your timing beat the clock.
    """)

    static let battery = String(localized: """
    Strøm+ replays your own days, hour by hour, with a battery in the house.

    Each day it finds the cheapest way to run the battery: charge from the grid in the cheapest hours, then cover your own use in the dearest hours. It starts and ends each day empty, because tomorrow's prices are only known from about 13:00.

    Charging pays the full price of that hour (spot, grid tariff, elafgift, VAT), and the losses are paid too. Nothing is sold back to the grid, and no solar panels are counted.
    """)

    static let batterySize = String(localized: """
    The saving a month for each battery size, at the power and efficiency set below.

    A battery only helps when there is a price gap to use. Once it is big enough to cover your evening use, each extra kWh mostly sits empty, so the curve flattens.
    """)

    static let solar = String(localized: """
    Strøm+ replays the last 12 months with panels on your roof.

    The sun: hour by hour, how much sunlight really reached your home (Open-Meteo's weather archive). From the sun's position, Strøm+ works out how much of it falls on panels facing your way at your tilt: direct sun, light from the sky and a little reflected from the ground.

    The panels: their peak power, minus the system losses, and a little less when the cells are hot.

    The money: since 2024 new Danish solar systems are settled instantly. You only save on power used in the same moment it is made, so Strøm+ checks every 15 minutes against your own use. What you use saves the full price (spot, grid tariff, elafgift, VAT). The rest is sold at the spot price minus the buyer's fee; when that is below zero, the surplus is assumed switched off.
    """)

    static let solarBattery = String(localized: """
    With panels, a battery has two ways to earn: it keeps surplus sun for later instead of selling it, and it charges from the grid in cheap hours, as on the Home battery page.

    Each day Strøm+ finds the best mix. Storing a kWh of sun costs what it would have sold for; using it later saves the full price of that hour, minus the battery's losses. Surplus that would have sold below zero is free to store.

    The battery starts and ends each day empty, covers only your own use, and sells nothing to the grid.
    """)

    static let roof = String(localized: """
    Every Danish roof has been measured from the air with lasers (Danmarks Højdemodel, a height every 40 cm). Strøm+ finds your building on the map at your home's pin, fits flat planes to those heights and gets each side of the roof: which way it faces and how steep it is.

    Panels of 1.13 × 1.72 m (a common 430 W size) are then fitted on each side in one tidy block, keeping 40 cm free along every edge, as mounting makers ask because the wind pulls hardest there (30–50 cm). Skylights seen on the aerial photo are kept free too. On a flat roof panels stand on low frames, half facing east and half west at 10°.

    Each side is rated by a year of sun at your home: "Good" makes at least 80 % of the best way to face here (south, 35°), "Fair" 65–80 %, and below that it's not worth it.

    Your plan starts with the best sides and stops when the panels make about what you use in a year; change any side's count as you like. Since 2024 surplus is sold at the spot price minus a fee, so panels beyond your own use pay back slowest. Sides with your own panels get no new ones.

    Not checked: shade from trees and neighbours, chimneys and the roof's condition. Only the house's location is sent, to Strøm+'s server at api.stromplus.dk.
    """)

    static let ownSolar = String(localized: """
    Strøm+ sees that your home has solar panels in three ways: a solar plant registered in BBR, the national building register (what the owner or installer reported, which can be old); power sent to the grid on your meter (from Eloverblik); and the panels you place on the roof.

    Sent to the grid: the meter counts power your panels make that you don't use at once. What you use straight from your panels never reaches the meter, so it isn't in your usage either. Earned: each kWh at the spot price of its quarter hour minus the buyer's fee from "The fine print", before tax.

    Tell Strøm+ where your panels are, and your plan only puts new panels on the other sides. Everything below then shows what more panels or a battery would add next to yours, from the power you still buy.
    """)
}
