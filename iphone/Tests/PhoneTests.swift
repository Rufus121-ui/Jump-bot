import XCTest
import UIKit

// Jump Bot on a virtual iPhone, pressed by a finger (XCUITest), with a picture of every step. It writes down what it finds (facts.txt) and goes
// on, so that one run shows everything.
final class PhoneTests: XCTestCase {
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let site = "https://jump-bot.pages.dev/"
    var began = Date()

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        began = Date()
        say("== " + name)
    }

    // MARK: writing down

    func say(_ text: String) {
        let line = String(format: "%6.1f ", Date().timeIntervalSince(began)) + text + "\n"
        let path = OUT + "/facts.txt"
        if let file = FileHandle(forWritingAtPath: path) {
            file.seekToEndOfFile()
            file.write(line.data(using: .utf8)!)
            file.closeFile()
        } else {
            try? line.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    func shot(_ name: String) {
        let data = XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.86)
        do { try data?.write(to: URL(fileURLWithPath: OUT + "/" + name + ".jpg")); say("picture " + name) } catch { say("no picture \(name): \(error)") }
    }

    func tree(_ app: XCUIApplication, _ name: String) {
        try? app.debugDescription.write(toFile: OUT + "/" + name + ".tree.txt", atomically: true, encoding: .utf8)
    }

    // MARK: looking and pressing

    func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    func open(_ address: String) {
        XCUIDevice.shared.system.open(URL(string: address)!)
        if !safari.wait(for: .runningForeground, timeout: 30) { say("Safari did not come up") }
    }

    func find(_ app: XCUIApplication, _ label: String, _ type: XCUIElement.ElementType = .any, part: Bool = false) -> XCUIElement {
        let rule = NSPredicate(format: part ? "label CONTAINS[c] %@" : "label ==[c] %@", label)
        return app.descendants(matching: type).matching(rule).firstMatch
    }

    @discardableResult
    func seen(_ app: XCUIApplication, _ label: String, part: Bool = false, wait: Double = 20) -> Bool {
        let there = find(app, label, part: part).waitForExistence(timeout: wait)
        say((there ? "ok       " : "MISSING  ") + label)
        return there
    }

    func at(_ app: XCUIApplication, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /* Brings a part of the page between the app's top bar and its bottom bar. */
    func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        let height = app.frame.height
        for _ in 0..<14 {
            let y = element.frame.midY
            if y > 150 && y < height - 190 { return }
            let way = max(-0.4, min(0.4, (Double(y) - Double(height) * 0.45) / Double(height)))
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: way > 0 ? 0.72 : 0.3))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: (way > 0 ? 0.72 : 0.3) - way)))
            pause(1)
        }
    }

    @discardableResult
    func press(_ app: XCUIApplication, _ label: String, _ type: XCUIElement.ElementType = .any, part: Bool = false, wait: Double = 15, long: Double = 0, scroll: Bool = false) -> Bool {
        let element = find(app, label, type, part: part)
        guard element.waitForExistence(timeout: wait) else { say("NOTHING TO PRESS  " + label); return false }
        if scroll { reveal(app, element) }
        let frame = element.frame
        let middle = at(app, frame.midX, frame.midY)
        if long > 0 { middle.press(forDuration: long) } else { middle.tap() }
        say(String(format: "pressed  %@  at %.0f,%.0f  (%.0f x %.0f)", label, frame.midX, frame.midY, frame.width, frame.height))
        return true
    }

    /* A line in one of the system's lists: a button, a cell or its words, but never a picture that happens to have the same name. */
    func row(_ app: XCUIApplication, _ label: String) -> XCUIElement? {
        for type in [XCUIElement.ElementType.button, .cell, .staticText] {
            let one = find(app, label, type)
            if one.exists && one.isHittable { return one }
        }
        return nil
    }

    func drag(_ app: XCUIApplication, up: Bool = true, by: Double = 0.45) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.28))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 - by : 0.28 + by))
        from.press(forDuration: 0.05, thenDragTo: to)
        pause(1.2)
    }

    /* The app's own bar at the bottom: found by its words, the lowest place on the screen that has them. */
    func tab(_ app: XCUIApplication, _ name: String) {
        let rule = NSPredicate(format: "label BEGINSWITH[c] %@", name)
        let all = app.descendants(matching: .any).matching(rule).allElementsBoundByIndex.map { $0.frame }.filter { $0.height > 20 && $0.height < 90 && $0.width < 140 }
        guard let frame = all.max(by: { $0.midY < $1.midY }) else { say("NO TAB  " + name); return }
        at(app, frame.midX, frame.midY).tap()
        say(String(format: "tab      %@  at %.0f,%.0f  (%.0f x %.0f)", name, frame.midX, frame.midY, frame.width, frame.height))
        pause(1.5)
    }
    let tabs = ["Home", "Market", "Coins", "History", "Settings"]

    // MARK: the way in

    func test1Site() {
        open(site)
        seen(safari, "Put it on your iPhone", part: true, wait: 60)
        pause(4)
        shot("site-1")
        tree(safari, "site-1")
        for i in 2...5 { drag(safari); shot("site-\(i)") }
    }

    func test2Try() {
        open(site + "try/")
        seen(safari, "Start bot", wait: 60)
        pause(5)
        shot("try-1-first")
        tree(safari, "try-1-first")
        // a slow finger: more than a second on the button
        press(safari, "Start bot", long: 1.3, scroll: true)
        pause(1)
        shot("try-2-pressed")
        if !seen(safari, "Stop buying", wait: 5) { press(safari, "Start bot", scroll: true); seen(safari, "Stop buying", wait: 10) }
        pause(3)
        shot("try-3-on")
        drag(safari); shot("try-4-home-lower")
        drag(safari); shot("try-5-home-lower")
        for (i, name) in tabs.enumerated() where i > 0 {
            tab(safari, name)
            shot("try-6-\(i)-\(name)")
            drag(safari); shot("try-6-\(i)-\(name)-lower")
        }
        drag(safari); shot("try-7-settings-lower")
        for _ in 0..<12 { drag(safari) }
        shot("try-8-settings-end")
        seen(safari, "Version 1.", part: true, wait: 3)
        tab(safari, "Home")
        shot("try-9-home-again")
        XCUIDevice.shared.orientation = .landscapeLeft
        pause(3)
        shot("try-10-landscape")
        XCUIDevice.shared.orientation = .portrait
        pause(3)
        shot("try-11-portrait-again")
    }

    // The share list as it opens: is "Add to Home Screen" there, does scrolling bring it, or must something be opened first?
    func test0Share() {
        open(site + "try/")
        seen(safari, "Start bot", wait: 90)
        pause(3)
        let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
        for name in ["More", "Page Menu"] where !(share.exists && share.isHittable) { press(safari, name, .button, wait: 3); pause(3) }
        guard share.exists else { say("NO SHARE"); return }
        share.tap()
        pause(9)
        shot("share-1-opens")
        tree(safari, "share-1-opens")
        say(row(safari, "Add to Home Screen") == nil ? "not on the screen when it opens" : "on the screen when it opens")
        for i in 1...2 { drag(safari, by: 0.4); pause(1); shot("share-2-scrolled-\(i)"); say("after scrolling \(i): " + (row(safari, "Add to Home Screen") == nil ? "not there" : "there")) }
        if let more = row(safari, "View More") { more.tap(); pause(2); shot("share-3-view-more"); say("after View More: " + (row(safari, "Add to Home Screen") == nil ? "not there" : "there")) }
    }

    func test3Install() {
        open(site)                                   // away from the app first, so that its page is opened anew
        seen(safari, "Put it on your iPhone", part: true, wait: 90)
        pause(2)
        shot("get-0-site")
        for turn in 1...3 where !steps().exists {
            press(safari, "Put it on your iPhone", part: true)
            say(steps().waitForExistence(timeout: 20) ? "ok       the steps open" : "MISSING  the steps, turn \(turn)")
        }
        pause(2)
        shot("get-1-steps")
        press(safari, "Close", .button, wait: 3)
        pause(1)
        let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
        for (name, short) in [("More", "more"), ("Page Menu", "lines"), ("More", "more-2"), ("Page Menu", "lines-2")] where !(share.exists && share.isHittable) {
            if press(safari, name, .button, wait: 3) {
                pause(3)
                shot("get-2-" + short)
                tree(safari, "get-2-" + short)
            }
        }
        guard share.waitForExistence(timeout: 3) else { say("NO SHARE"); shot("get-3-no-share"); tree(safari, "get-3-no-share"); return }
        say("Share at \(share.frame)")
        share.tap()
        pause(4)
        shot("get-3-share")
        tree(safari, "get-3-share")
        for i in 1...6 where row(safari, "Add to Home Screen") == nil {
            if let more = row(safari, "View More") {
                say("pressed  View More at \(more.frame)")
                more.tap()
                pause(2)
            } else {
                drag(safari, by: 0.4)
            }
            shot("get-4-list-\(i)")
        }
        guard let line = row(safari, "Add to Home Screen") else { say("NO Add to Home Screen"); tree(safari, "get-4-none"); return }
        say("Add to Home Screen at \(line.frame)")
        line.tap()
        pause(3)
        shot("get-5-add")
        tree(safari, "get-5-add")
        press(safari, "Add", .button, wait: 8)
        pause(5)
        shot("get-6-after")
        tree(home, "get-6-after")
    }

    func test4App() {
        XCUIDevice.shared.press(.home)
        pause(2)
        let icon = home.icons["Jump Bot"].firstMatch
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
        guard icon.exists && icon.isHittable else { say("NO ICON on the Home Screen"); shot("app-0-no-icon"); return }
        let from = Date()
        icon.tap()
        pause(0.4)
        shot("app-1-opening")
        pause(1)
        shot("app-2-opening")
        pause(6)
        shot("app-3-open")
        var app = home
        for id in ["com.apple.webapp", "com.apple.WebApp", "com.apple.WebKit.WebApp", "com.apple.mobilesafari"] {
            let one = XCUIApplication(bundleIdentifier: id)
            say("\(id): state \(one.state.rawValue)")
            if app === home && one.state == .runningForeground { app = one }
        }
        seen(app, "Start bot", wait: 300)
        say(String(format: "Jump Bot from the Home Screen: %.0f s after the tap", Date().timeIntervalSince(from)))
        pause(3)
        shot("app-3-up")
        press(app, "Start bot", wait: 10, scroll: true)
        seen(app, "Stop buying", wait: 20)
        shot("app-4-on")
        for (i, name) in tabs.enumerated() where i > 0 {
            tab(app, name)
            shot("app-5-\(i)-\(name)")
        }
        tab(app, "Home")
        XCUIDevice.shared.press(.home)
        pause(20)
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
        icon.tap()
        pause(4)
        shot("app-6-back")
        pause(6)
        shot("app-6-back-later")
    }

    // Light colours from the start: how does the top of the screen look then?
    func test9Light() {
        XCUIDevice.shared.press(.home)
        pause(2)
        let icon = home.icons["Jump Bot"].firstMatch
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
        guard icon.exists && icon.isHittable else { say("NO ICON"); return }
        icon.tap()
        let app = XCUIApplication(bundleIdentifier: "com.apple.webapp")
        seen(app, "Settings", part: true, wait: 240)
        pause(5)
        shot("light-app-home")
        tab(app, "Settings")
        shot("light-app-settings")
    }

    // A page that has nothing to do with Jump Bot, put on the Home Screen the same way: how long does this phone take to open its very first app of
    // that kind? (Jump Bot's first start took one to five minutes on iOS 27, and seconds after that.)
    func testDControl() {
        open("https://example.com/")
        seen(safari, "Example Domain", part: true, wait: 60)
        pause(3)
        let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
        for name in ["More", "Page Menu"] where !(share.exists && share.isHittable) { press(safari, name, .button, wait: 3); pause(3) }
        guard share.exists else { say("NO SHARE"); return }
        share.tap()
        pause(6)
        for _ in 1...4 where row(safari, "Add to Home Screen") == nil { if let more = row(safari, "View More") { more.tap(); pause(2) } else { drag(safari, by: 0.4) } }
        guard let line = row(safari, "Add to Home Screen") else { say("NO LINE"); return }
        line.tap()
        pause(4)
        press(safari, "Add", .button, wait: 8)
        pause(4)
        XCUIDevice.shared.press(.home)
        pause(2)
        let icon = home.icons.matching(NSPredicate(format: "label BEGINSWITH 'Example'")).firstMatch
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
        guard icon.exists && icon.isHittable else { say("NO ICON"); return }
        let from = Date()
        icon.tap()
        let there = XCUIApplication(bundleIdentifier: "com.apple.webapp").staticTexts["Example Domain"].firstMatch.waitForExistence(timeout: 420)
        say(String(format: "example.com from the Home Screen: %@ after %.0f s", there ? "open" : "NOT open", Date().timeIntervalSince(from)))
        shot("control")
        XCUIDevice.shared.press(.home)
    }

    // The strip with the clock above an app from the Home Screen: which of four small pages (strip/, served by run.sh) has the right colour there,
    // when it opens in light, when the phone goes dark while it is open, and when it is light again as you come back?
    func testFStrip() {
        // One page after the other, each one completely: a slow Mac may not get to the last one.
        for n in ["B", "A", "C", "D"] {
            XCUIDevice.shared.appearance = .light
            open("http://localhost:8123/" + n.lowercased() + "/")
            pause(12)
            let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
            for name in ["More", "Page Menu"] where !(share.exists && share.isHittable) { press(safari, name, .button, wait: 3); pause(3) }
            guard share.exists else { say("NO SHARE " + n); continue }
            share.tap()
            pause(6)
            for _ in 1...4 where row(safari, "Add to Home Screen") == nil { if let more = row(safari, "View More") { more.tap(); pause(3) } else { drag(safari, by: 0.4) } }
            guard let line = row(safari, "Add to Home Screen") else { say("NO LINE " + n); continue }
            line.tap()
            pause(5)
            press(safari, "Add", .button, wait: 15)
            pause(8)
            XCUIDevice.shared.press(.home)
            pause(3)
            let icon = home.icons["Strip " + n].firstMatch
            func tapIcon() -> Bool {
                for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
                guard icon.exists && icon.isHittable else { say("NO ICON " + n); return false }
                icon.tap()
                return true
            }
            guard tapIcon() else { continue }
            _ = XCUIApplication(bundleIdentifier: "com.apple.webapp").staticTexts["Strip " + n].firstMatch.waitForExistence(timeout: 200)
            pause(6)
            shot("strip-\(n)-1-opened-light")
            XCUIDevice.shared.appearance = .dark
            pause(6)
            shot("strip-\(n)-2-now-dark")
            XCUIDevice.shared.appearance = .light
            pause(6)
            shot("strip-\(n)-3-light-again")
            XCUIDevice.shared.appearance = .dark
            pause(4)
            XCUIDevice.shared.press(.home)
            pause(3)
            XCUIDevice.shared.appearance = .light
            pause(4)
            _ = tapIcon()
            pause(8)
            shot("strip-\(n)-4-back-light")
            XCUIDevice.shared.press(.home)
            pause(3)
        }
        XCUIDevice.shared.appearance = .dark
    }

    // The page that is online, three ways (strip/make.py): what does the strip above it do?
    func testHStrip() {
        for n in ["R", "S", "T"] {
            XCUIDevice.shared.appearance = .light
            open("http://localhost:8123/" + n.lowercased() + "/")
            pause(15)
            let share = safari.buttons.matching(NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")).firstMatch
            for name in ["More", "Page Menu"] where !(share.exists && share.isHittable) { press(safari, name, .button, wait: 3); pause(3) }
            guard share.exists else { say("NO SHARE " + n); continue }
            share.tap()
            pause(6)
            for _ in 1...4 where row(safari, "Add to Home Screen") == nil { if let more = row(safari, "View More") { more.tap(); pause(3) } else { drag(safari, by: 0.4) } }
            guard let line = row(safari, "Add to Home Screen") else { say("NO LINE " + n); continue }
            line.tap()
            pause(5)
            press(safari, "Add", .button, wait: 15)
            pause(8)
            XCUIDevice.shared.press(.home)
            pause(3)
            let icon = home.icons["Strip " + n].firstMatch
            func tapIcon() -> Bool {
                for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
                guard icon.exists && icon.isHittable else { say("NO ICON " + n); return false }
                icon.tap()
                return true
            }
            guard tapIcon() else { continue }
            let app = XCUIApplication(bundleIdentifier: "com.apple.webapp")
            seen(app, "Settings", part: true, wait: 240)
            pause(6)
            shot("strip-\(n)-1-opened-light")
            XCUIDevice.shared.appearance = .dark
            pause(6)
            shot("strip-\(n)-2-now-dark")
            XCUIDevice.shared.appearance = .light
            pause(6)
            shot("strip-\(n)-3-light-again")
            XCUIDevice.shared.appearance = .dark
            pause(4)
            XCUIDevice.shared.press(.home)
            pause(3)
            XCUIDevice.shared.appearance = .light
            pause(4)
            _ = tapIcon()
            pause(8)
            shot("strip-\(n)-4-back-light")
            tab(app, "Settings")
            press(app, "Dark", .button, wait: 8, scroll: true)
            pause(4)
            shot("strip-\(n)-5-chosen-dark")
            press(app, "Light", .button, wait: 8, scroll: true)
            pause(4)
            shot("strip-\(n)-6-chosen-light")
            press(app, "Auto", .button, wait: 8, scroll: true)
            pause(1)
            XCUIDevice.shared.press(.home)
            pause(3)
        }
        XCUIDevice.shared.appearance = .dark
    }

    // Without internet (run.sh takes the site and Kraken away): the app must open from the Home Screen, say it, and the demo must work.
    func testBOffline() {
        XCUIDevice.shared.press(.home)
        pause(2)
        let icon = home.icons["Jump Bot"].firstMatch
        for _ in 0..<4 where !(icon.exists && icon.isHittable) { home.swipeLeft(); pause(1.5) }
        guard icon.exists && icon.isHittable else { say("NO ICON"); return }
        icon.tap()
        let app = XCUIApplication(bundleIdentifier: "com.apple.webapp")
        seen(app, "Settings", part: true, wait: 240)
        pause(12)
        shot("off-1-opens")
        press(app, "Change where prices come from", part: true)
        pause(2)
        press(app, "Demo", part: true, wait: 5)
        pause(3)
        if find(app, "Start bot").exists { press(app, "Start bot", scroll: true) }
        say(find(app, "Skip").waitForExistence(timeout: 180) ? "ok       the demo works, the bot asks" : "MISSING  no question in 3 minutes")
        shot("off-2-demo")
    }

    // The words at the end of the steps: when they are there, the steps are open. ("Close" is also the name of a button of Safari's.)
    func steps() -> XCUIElement { find(safari, "Then open Jump Bot from your Home Screen", part: true) }

    // The site's yellow button, five times on a page that was just opened: does the first tap work?
    func testCSiteTap() {
        for turn in 1...5 {
            open(site + "?turn=\(turn)")
            guard find(safari, "Put it on your iPhone", part: true).waitForExistence(timeout: 90) else { say("turn \(turn): no page"); continue }
            pause(turn == 1 ? 8 : 3)
            press(safari, "Put it on your iPhone", part: true)
            say("turn \(turn): " + (steps().waitForExistence(timeout: 15) ? "ok, the first tap opens the steps" : "THE FIRST TAP DID NOTHING"))
            shot("tap-\(turn)")
        }
    }

    // A plain tap and a slow one (0.7 and 2 seconds) on the bot's button, with live prices.
    func test8Start() {
        open(site + "try/")
        seen(safari, "Start bot", wait: 90)
        pause(6)
        press(safari, "Start bot", scroll: true)
        seen(safari, "Stop buying", wait: 8)
        press(safari, "Stop buying", wait: 2, long: 0.7, scroll: true)
        seen(safari, "Start bot", wait: 8)
        press(safari, "Start bot", wait: 2, long: 2, scroll: true)
        seen(safari, "Stop buying", wait: 8)
        shot("start-slow")
    }

    // The address with the steps, opened by itself: do they come up?
    func testAGet() {
        open(site + "try/#get")
        say(steps().waitForExistence(timeout: 90) ? "ok       the steps open by themselves" : "MISSING  the steps")
        pause(2)
        shot("get-by-itself")
    }

    // The demo, because its prices jump: the bot must ask, and Buy must buy.
    func test5Demo() {
        open(site + "try/")
        seen(safari, "Market", part: true, wait: 40)
        pause(3)
        press(safari, "Kraken", part: true, wait: 10)
        pause(2)
        shot("demo-1-choose")
        tree(safari, "demo-1-choose")
        press(safari, "Demo", part: true, wait: 5)
        pause(3)
        shot("demo-2-on")
        if find(safari, "Start bot").exists { press(safari, "Start bot", scroll: true); pause(2) }
        shot("demo-3-started")
        for turn in 1...3 where !find(safari, "Bought", part: true).exists {
            guard find(safari, "Skip").waitForExistence(timeout: 240) else { say("MISSING  no question in 4 minutes"); break }
            say("ok       the bot asks (\(turn))")
            pause(1)
            shot("demo-4-asks")
            let place = safari.frame
            let skip = find(safari, "Skip")
            if skip.exists { let f = skip.frame; at(safari, place.width * 0.65, f.midY).tap(); say("pressed  Buy") }      // Buy is the wide one beside Skip
            if find(safari, "Bought", part: true).waitForExistence(timeout: 4) { say("ok       bought") }
        }
        pause(2)
        shot("demo-5-bought")
        pause(20)
        shot("demo-6-later")
        seen(safari, "Bought", part: true, wait: 2)
        for _ in 0..<4 where !find(safari, "Sell", .button, part: true).exists { drag(safari) }
        shot("demo-7-trade")
    }

    // Typing: does the page jump or zoom when the keyboard comes?
    func test6Typing() {
        open(site + "try/")
        seen(safari, "Settings", part: true, wait: 40)
        pause(3)
        tab(safari, "Settings")
        let fields = safari.webViews.firstMatch.descendants(matching: .textField)
        say("fields: \(fields.count)")
        let first = fields.firstMatch
        guard first.waitForExistence(timeout: 5) else { tree(safari, "type-0"); return }
        first.tap()
        pause(2)
        shot("type-1-keyboard")
        first.typeText("5")
        pause(1)
        shot("type-2-typed")
        tree(safari, "type-2-typed")
        for name in ["Done", "selected"] where safari.buttons[name].exists { safari.buttons[name].tap(); break }
        pause(2)
        shot("type-3-after")
    }

    // The same in light colours.
    func test7Light() {
        XCUIDevice.shared.appearance = .light
        open(site + "try/")
        seen(safari, "Settings", part: true, wait: 40)
        pause(4)
        shot("light-1-home")
        tab(safari, "Market"); shot("light-2-market")
        tab(safari, "Settings"); shot("light-3-settings")
        XCUIDevice.shared.appearance = .dark
        pause(2)
    }
}
