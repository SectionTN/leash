import Foundation
import LeashCore

@main
struct CheckDemo {
    static func main() {
        let config = Demo.configuration
        let now = Date()
        let calendar = Calendar.leash
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let snapshot = Demo.snapshot(for: config, at: now)
        var failures: [String] = []

        func check(_ condition: Bool, _ message: String) {
            if !condition { failures.append(message) }
        }

        func sum(_ values: [UsageTotals]) -> UsageTotals {
            values.reduce(.zero) { UsageTotals(bytesIn: $0.bytesIn + $1.bytesIn, bytesOut: $0.bytesOut + $1.bytesOut) }
        }

        check(config.plans.count == 2, "Expected both sample plans.")
        check(snapshot.todayTotal.total == 600 * Bytes.megabyte, "Today should total 600 MB.")
        for plan in config.plans {
            func history(_ start: Date, _ end: Date) -> UsageHistory {
                let request = HistoryRequest(planID: plan.id, from: start, to: end)
                return Demo.history(request, configuration: config, at: now)
            }

            let start = plan.startDay.start(in: calendar)
            let period = history(start, tomorrow)
            let past = history(start, today)
            let current = history(today, tomorrow)
            let name = plan.name
            let totals = sum(period.hours.map(\.totals))
            check(totals == sum(period.apps.map(\.totals)), "\(name) app totals differ from the chart.")
            check(totals.bytesIn > 0 && totals.bytesOut > 0, "\(name) needs downloads and uploads.")
            check(period.hours == past.hours + current.hours, "\(name) has inconsistent hour boundaries.")
            check(period.firstHour == current.firstHour, "\(name) lost the first hour when changing the range.")
            let split = Dictionary(grouping: past.apps + current.apps, by: \.app).mapValues { sum($0.map(\.totals)) }
            check(
                split == Dictionary(uniqueKeysWithValues: period.apps.map { ($0.app, $0.totals) }),
                "\(name) app totals change when splitting the period.")
            if plan.id == snapshot.planID {
                let apps = snapshot.apps.filter { $0.today.total > 0 }
                check(sum(past.hours.map(\.totals)).total == 17 * Bytes.gigabyte, "Expected 17 GB before today.")
                check(sum(current.hours.map(\.totals)) == snapshot.todayTotal, "Today's totals differ.")
                check(
                    Dictionary(uniqueKeysWithValues: apps.map { ($0.app, $0.today) })
                        == Dictionary(uniqueKeysWithValues: current.apps.map { ($0.app, $0.totals) }),
                    "Today's app totals differ from the preview.")
            } else {
                check(current.hours.isEmpty && current.apps.isEmpty, "\(name) shows usage while disconnected.")
            }

            func edit(started daysAgo: Int, length: Int) -> FilterConfiguration {
                let date = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
                let edited = Plan(
                    id: plan.id, name: name, size: plan.size, periodDays: length,
                    startDay: CalendarDay(date, calendar: calendar), networks: plan.networks)
                var changed = config
                changed.plans = [edited]
                return changed
            }

            let range = HistoryRequest(planID: plan.id, from: start, to: today)
            let older = Demo.history(range, configuration: edit(started: 730, length: 30), at: now)
            check(older == past, "\(name) lost recent history after moving the plan start back two years.")
            if plan.id == snapshot.planID {
                for (daysAgo, periodDays, gigabytes) in [(0, 30, 0), (17, 7, 3)] {
                    let edited = edit(started: daysAgo, length: periodDays)
                    let live = Demo.snapshot(for: edited, at: now)
                    let from = edited.plans[0].period(containing: now, calendar: calendar).start
                    let request = HistoryRequest(planID: plan.id, from: from, to: today)
                    let visible = Demo.history(request, configuration: edited, at: now)
                    let measured = sum(visible.hours.map(\.totals)).total
                    check(measured == Bytes(gigabytes) * .gigabyte, "Unexpected total for \(periodDays) days.")
                    check(live.period?.countedBeforeToday == measured, "Wrong balance for \(periodDays) days.")
                }
            }
        }
        guard failures.isEmpty else {
            for failure in failures { print(failure) }
            exit(1)
        }
        print("Preview totals match across plans, apps and hours.")
    }
}
