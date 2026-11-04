import XCTest
@testable import QuestCore

final class CoreTests: XCTestCase {
    var s: WorkSchedule { var s = WorkSchedule(); s.timeZone = "America/New_York"; return s }
    func date(_ str: String) -> Date { ISO8601DateFormatter().date(from:str)! }
    func snapshot(_ time: String) -> IncomeSnapshot { IncomeCalculator.calculate(at:date(time),schedule:s) }
    func testDefaultDay() {
        for (hour,minute,cents) in [(8,0,0),(9,0,0),(10,0,2500),(12,0,7500),(12,30,7500),(13,0,7500),(17,0,17500),(23,0,17500)] {
            let str = String(format:"2026-11-04T%02d:%02d:00-05:00",hour,minute)
            XCTAssertEqual(snapshot(str).cents,Int64(cents),str)
        }
        XCTAssertEqual(snapshot("2026-11-07T12:00:00-05:00").cents,0)
        XCTAssertEqual(snapshot("2026-11-05T00:00:00-05:00").cents,0)
    }
    func testBreakAndETA() {
        let n = snapshot("2026-11-04T11:00:00-05:00")
        XCTAssertEqual(IncomeCalculator.eta(targetCents:10000,snapshot:n,schedule:s),date("2026-11-04T14:00:00-05:00"))
        XCTAssertNil(IncomeCalculator.eta(targetCents:20000,snapshot:n,schedule:s))
        XCTAssertEqual(snapshot("2026-11-04T12:00:00-05:00").status,"On a break")
        XCTAssertEqual(snapshot("2026-11-04T13:00:00-05:00").status,"On the clock")
    }
    func testRoundingAndRecalculation() {
        let t = date("2026-11-04T09:00:01-05:00")
        XCTAssertEqual(IncomeCalculator.calculate(at:t,schedule:s).cents,0)
        var changed = s; changed.hourlyCents = 5000
        XCTAssertEqual(IncomeCalculator.calculate(at:date("2026-11-04T10:00:00-05:00"),schedule:changed).cents,5000)
        let first = snapshot("2026-11-04T14:25:00-05:00")
        XCTAssertEqual(first.cents,snapshot("2026-11-04T14:25:00-05:00").cents)
    }
    func testDST() {
        var schedule = s; schedule.weekdays = [1]; schedule.start = 0; schedule.end = 240; schedule.breaks = []
        XCTAssertEqual(IncomeCalculator.calculate(at:date("2026-03-08T04:00:00-04:00"),schedule:schedule).cents,7500)
        XCTAssertEqual(IncomeCalculator.calculate(at:date("2026-11-01T04:00:00-05:00"),schedule:schedule).cents,12500)
    }
    func testValidation() {
        var invalid = s; invalid.hourlyCents = 0; XCTAssertThrowsError(try invalid.validate())
        invalid = s; invalid.end = invalid.start; XCTAssertThrowsError(try invalid.validate())
        invalid = s; invalid.breaks.append(.init(start:730,end:800)); XCTAssertThrowsError(try invalid.validate())
        invalid = s; invalid.breaks.append(.init(start:600,end:615)); XCTAssertNoThrow(try invalid.validate())
    }
    func testMilestones() throws {
        let products = try ProductCSV.parse(ProductCSV.example)
        XCTAssertNil(AchievementEngine.snapshot(cents:0,products:products).previous)
        let exact = AchievementEngine.snapshot(cents:1850,products:products)
        XCTAssertEqual(exact.previous?.id,"labubu"); XCTAssertEqual(exact.next?.id,"babymonster"); XCTAssertEqual(exact.progress,0)
        XCTAssertEqual(AchievementEngine.snapshot(cents:2175,products:products).progress,0.5)
        XCTAssertNil(AchievementEngine.snapshot(cents:22650,products:products).next)
    }
    func testCSV() throws {
        let prefix = "id,name,price_usd,emoji,icon\n"
        let p = try ProductCSV.parse(prefix+"custom,\"咖啡, \"\"special\"\"\",3.50,☕️,unknown\n")
        XCTAssertEqual(p.first?.name,"咖啡, \"special\""); XCTAssertEqual(p.first?.cents,350)
        for body in ["a,A,0,🌟,\n","a,A,-1,🌟,\n","a,A,no,🌟,\n","a,A,1.234,🌟,\n","a,A,1,🌟,\na,B,2,🌟,\n","a,\"broken,1,🌟,\n"] {
            XCTAssertThrowsError(try ProductCSV.parse(prefix+body)) { XCTAssertTrue($0.localizedDescription.contains("Line")) }
        }
    }
    func testSamePriceProductsUnlockTogether() throws {
        let products = try ProductCSV.parse(ProductCSV.example)
        XCTAssertEqual(products.count,12)
        XCTAssertEqual(products.first?.cents,1850)
        XCTAssertEqual(products.last?.cents,22650)
        let before = AchievementEngine.snapshot(cents:4999,products:products)
        XCTAssertEqual(before.nextGroup.map(\.id),["anker","stanley"])
        let exact = AchievementEngine.snapshot(cents:5000,products:products)
        XCTAssertEqual(exact.previousGroup.map(\.id),["anker","stanley"])
        XCTAssertEqual(exact.next?.id,"dualsense")
        XCTAssertEqual(exact.progress,0)
        XCTAssertEqual(AchievementEngine.snapshot(cents:5450,products:products).progress,0.5)
        let last = IncomeCalculator.calculate(at:date("2026-11-04T17:00:00-05:00"),schedule:s)
        XCTAssertNil(IncomeCalculator.eta(targetCents:22650,snapshot:last,schedule:s))
    }
    func testProductAwareDemoStart() throws {
        let products = try ProductCSV.parse(ProductCSV.example)
        var demo = DemoClock(); demo.startingCents = products.first!.cents - 100; demo.restart(at:100)
        XCTAssertEqual(demo.cents(at:100),1750)
        XCTAssertEqual(AchievementEngine.snapshot(cents:demo.cents(at:101),products:products).previous?.id,"labubu")
        XCTAssertEqual(AchievementEngine.snapshot(cents:demo.cents(at:105),products:products).previous?.id,"babymonster")
    }
    func testDemoIsolationAndReplay() {
        var clock = DemoClock(); clock.restart(at:100)
        XCTAssertEqual(clock.cents(at:100),400); XCTAssertEqual(clock.cents(at:105),1400)
        clock.toggle(at:105); XCTAssertEqual(clock.cents(at:200),1400)
        clock.toggle(at:200); XCTAssertEqual(clock.cents(at:201),1600)
        clock.restart(at:300); XCTAssertEqual(clock.cents(at:305),1400)
        XCTAssertEqual(s.hourlyCents,2500)
    }
}
