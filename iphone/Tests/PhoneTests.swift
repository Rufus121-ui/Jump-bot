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

    @discardableResult
    func press(_ app: XCUIApplication, _ label: String, _ type: XCUIElement.ElementType = .any, part: Bool = false, wait: Double = 15, long: Double = 0) -> Bool {
        let element = find(app, label, type, part: part)
        guard element.waitForExistence(timeout: wait) else { say("NOTHING TO PRESS  " + label); return false }
        let frame = element.frame
        let middle = at(app, frame.midX, frame.midY)
        if long > 0 { middle.press(forDuration: long) } else { middle.tap() }
        say(String(format: "pressed  %@  at %.0f,%.0f  (%.0f x %.0f)", label, frame.midX, frame.midY, frame.width, frame.height))
        return true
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
        press(safari, "Start bot", long: 1.3)
        pause(1)
        shot("try-2-pressed")
        if !seen(safari, "Stop buying", wait: 5) { press(safari, "Start bot"); seen(safari, "Stop buying", wait: 10) }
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

    func test3Install() {
        open(site + "try/#get")
        pause(6)
        shot("get-1-steps")
        tree(safari, "get-1-steps")
        // Safari's own bar: the three dots (new iPhones) or Share itself
        var opened = false
        for name in ["More", "Page Menu", "Share"] where !opened { opened = press(safari, name, .button, wait: 3) }
        pause(2)
        shot("get-2-safari-menu")
        tree(safari, "get-2-safari-menu")
        if !find(safari, "Add to Home Screen").exists {
            press(safari, "Share", .button, wait: 3)
            pause(3)
            shot("get-3-share")
            tree(safari, "get-3-share")
        }
        for i in 1...4 {
            let row = find(safari, "Add to Home Screen")
            if row.exists && row.isHittable { break }
            if i == 1, find(safari, "View More").exists {
                press(safari, "View More")
                pause(2)
                shot("get-4-more")
            } else {
                drag(safari, by: 0.35)
            }
        }
        shot("get-5-list")
        press(safari, "Add to Home Screen", wait: 5)
        pause(3)
        shot("get-6-add")
        tree(safari, "get-6-add")
        press(safari, "Add", .button, wait: 8)
        pause(4)
        shot("get-7-after")
        XCUIDevice.shared.press(.home)
        pause(3)
        shot("get-8-home-screen")
        tree(home, "get-8-home-screen")
    }

    func test4App() {
        XCUIDevice.shared.press(.home)
        pause(2)
        let icon = home.icons["Jump Bot"].firstMatch
        for _ in 0..<3 where !icon.exists { home.swipeLeft(); pause(1) }
        guard icon.exists else { say("NO ICON on the Home Screen"); shot("app-0-no-icon"); return }
        icon.tap()
        pause(0.4)
        shot("app-1-opening")
        pause(1)
        shot("app-2-opening")
        pause(6)
        shot("app-3-open")
        var app = home
        for id in ["com.apple.webapp", "com.apple.WebApp"] {
            let one = XCUIApplication(bundleIdentifier: id)
            say("\(id): state \(one.state.rawValue)")
            if one.state == .runningForeground { app = one }
        }
        tree(app, "app-3-open")
        press(app, "Start bot", wait: 10)
        pause(3)
        shot("app-4-on")
        for (i, name) in tabs.enumerated() where i > 0 {
            tab(app, name)
            shot("app-5-\(i)-\(name)")
        }
        tab(app, "Home")
        XCUIDevice.shared.press(.home)
        pause(20)
        icon.tap()
        pause(4)
        shot("app-6-back")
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
        if find(safari, "Start bot").exists { press(safari, "Start bot"); pause(2) }
        shot("demo-3-started")
        let skip = find(safari, "Skip")
        say(skip.waitForExistence(timeout: 240) ? "ok       the bot asks" : "MISSING  no question in 4 minutes")
        pause(1)
        shot("demo-4-asks")
        tree(safari, "demo-4-asks")
        press(safari, "Buy", part: true, wait: 3)
        pause(2)
        shot("demo-5-bought")
        pause(20)
        shot("demo-6-later")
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
}
