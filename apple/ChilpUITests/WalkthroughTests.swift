import XCTest

/// A slow walk through the app with real taps, filmed by CI. Every tap must do its job;
/// a miss is written down and the walk goes on, so one dead button never hides another.
final class WalkthroughTests: XCTestCase {
    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    var failures: [String] = []

    override func setUp() { continueAfterFailure = true }

    func mark(_ s: String) { print("MARK \(Date().timeIntervalSince1970) \(s)") }
    func pause(_ s: Double = 0.9) { Thread.sleep(forTimeInterval: s) }

    func check(_ ok: Bool, _ what: String) {
        print("CHECK \(ok ? "ok" : "FAIL") \(what)")
        if !ok { failures.append(what) }
    }

    func allowAlerts(_ tries: Int = 4) {
        for _ in 0..<tries {
            let b = springboard.buttons["Allow"]
            let ok = springboard.buttons["OK"]
            if b.waitForExistence(timeout: 3) { b.tap(); pause(1) }
            else if ok.exists { ok.tap(); pause(1) }
            else { return }
        }
    }

    /// Tap, then wait for the proof that the tap worked.
    func tap(_ e: XCUIElement, _ what: String, expect: XCUIElement? = nil, gone: XCUIElement? = nil) {
        mark(what)
        guard e.waitForExistence(timeout: 8) else { check(false, "\(what): not on screen"); return }
        if e.isHittable { e.tap() } else { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        var ok = true
        if let expect { ok = expect.waitForExistence(timeout: 6) }
        if let gone { ok = ok && gone.waitForNonExistence(timeout: 6) }
        check(ok, what)
        pause()
    }

    func any(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch }

    func testWalkthrough() {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home"]
        app.launch()
        allowAlerts()
        let settings = app.buttons["Settings"], back = app.buttons["Back"]
        check(settings.waitForExistence(timeout: 20), "Home is up")
        // Speech setup may take a while on a fresh simulator; note how long New note stays off.
        let new = app.buttons["New note"]
        let t0 = Date()
        while !(new.exists && new.isEnabled), Date().timeIntervalSince(t0) < 40 { pause(0.5) }
        print("NOTE New note usable after \(Int(Date().timeIntervalSince(t0))) s")
        allowAlerts(1)
        pause(1.5)

        // New note, typed.
        tap(new, "New note opens into mic and pen", expect: app.buttons["Type a new note"])
        check(app.buttons["Say a new note"].exists, "The blue button became the mic")
        pause(1)
        let field = app.textFields.firstMatch
        tap(app.buttons["Type a new note"], "Pen opens a note with a field", expect: field)
        check(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard is up without a second tap")
        if !app.keyboards.firstMatch.exists && field.exists { field.tap(); pause() }
        for item in ["Milk", "Eggs"] where field.exists {
            mark("Type \(item)")
            field.typeText(item)
            pause(0.5)
            field.typeText("\n")
            check(app.staticTexts[item].waitForExistence(timeout: 12), "\(item) landed in the list")
            pause()
        }
        let hide = app.buttons["Hide the keyboard"]
        if hide.exists { tap(hide, "Hide the keyboard", gone: app.keyboards.firstMatch) }
        if app.staticTexts["Milk"].exists {
            mark("Tick Milk"); app.staticTexts["Milk"].tap()
            check(any("1 done").waitForExistence(timeout: 4), "Milk is ticked")
            pause()
        }
        tap(back, "Back from the note", expect: settings)

        // Folders.
        let seeAll = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "See all"))
        mark("scroll"); app.swipeUp(velocity: .slow); pause()
        tap(seeAll.element(boundBy: max(0, seeAll.count - 1)), "See all folders", expect: app.staticTexts["Folders"])
        tap(app.buttons["Edit"], "Edit on All folders", expect: app.buttons["Done"])
        tap(app.buttons["Done"], "Done on All folders", expect: app.buttons["Edit"])
        let lists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lists, ")).firstMatch
        tap(lists, "Open the Lists folder", expect: any("last changed"))
        pause(1)
        tap(app.buttons["List view"], "Switch to list")
        check(app.buttons["List view"].isSelected, "List view is on")
        tap(app.buttons["Box view"], "Switch to boxes")
        check(app.buttons["Box view"].isSelected, "Box view is on")
        tap(back, "Back from the folder", expect: app.staticTexts["Folders"], gone: any("last changed"))

        // New folder.
        let name = app.textFields.firstMatch
        tap(app.buttons["New folder"], "New folder sheet", expect: app.buttons["Create"])
        if name.exists {
            if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { name.tap(); pause(0.5) }
            mark("Type Garden"); name.typeText("Garden"); pause()
            tap(app.buttons["Create"], "Create the folder", expect: app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Garden, ")).firstMatch, gone: app.buttons["Create"])
        }
        tap(back, "Back from All folders", expect: settings)

        // Settings, search, recent.
        tap(settings, "Settings opens", expect: app.buttons["Close"])
        pause(1)
        tap(app.buttons["Close"], "Settings closes", gone: app.buttons["Close"])
        mark("scroll"); app.swipeDown(velocity: .slow); pause()
        tap(app.buttons["Edit"], "Edit on Home", expect: app.buttons["Done"])
        tap(app.buttons["Done"], "Done on Home", expect: app.buttons["Edit"])
        tap(seeAll.firstMatch, "See all recent", expect: app.staticTexts["Every note, newest first"])
        tap(back, "Back from Recent", expect: settings)
        tap(any("Search anything"), "Search opens", expect: back)
        tap(back, "Back from Search", expect: settings)

        // The system gesture: swipe from the left edge.
        tap(seeAll.firstMatch, "See all recent again", expect: app.staticTexts["Every note, newest first"])
        mark("Swipe back")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        check(settings.waitForExistence(timeout: 4), "Swipe from the edge goes back")
        check(app.state == .runningForeground, "The app is still running")
        pause(1.5)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// A recorded voice goes in where the microphone would, and the words must land. Real recogniser.
    func testSpeech() { speak(["-speechClip", "/tmp/xchilp-clip.wav"]) }

    /// The same talk with no recogniser at all, for when the cloud phone has none. Must be labelled as simulated.
    func testSimulatedSpeech() { speak(["-speechWords", "add milk eggs and bread|and two onions|tick milk"]) }

    func speak(_ how: [String]) {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home"] + how
        app.launch()
        allowAlerts()
        let settings = app.buttons["Settings"]
        check(settings.waitForExistence(timeout: 20), "Home is up")
        pause(1.5)
        tap(app.buttons["New note"], "New note opens into mic and pen", expect: app.buttons["Say a new note"])
        tap(app.buttons["Say a new note"], "Mic starts a new note", expect: app.buttons["Tap to stop"])
        allowAlerts(2)
        for w in ["Milk", "Eggs", "onions"] { check(any(w).waitForExistence(timeout: 25), "\(w) was written while talking") }
        check(any("1 done").waitForExistence(timeout: 12), "Saying tick milk ticked it")
        print("NOTE on screen: " + app.staticTexts.allElementsBoundByIndex.prefix(30).map { $0.label }.joined(separator: " | "))
        pause(1)
        tap(app.buttons["Tap to stop"], "Tap to stop", expect: app.buttons["Tap to talk"])
        pause(1.5)
        tap(app.buttons["Back"], "Back from the note", expect: settings)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }
}
