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
        pause(1.5)

        // Recent notes: swipe the pages sideways, open one, come back.
        func page(_ t: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t + ", ")).firstMatch }
        let wide = app.frame.width
        mark("Swipe the pages")
        page("Dinner for six").swipeLeft(velocity: .slow); pause(1)
        let last = page("Sunday")
        if last.frame.minX > wide - 40 { page("Dealer call 1").swipeLeft(velocity: .slow); pause(1) }
        check(last.exists && last.frame.maxX <= wide + 60 && last.frame.minX >= 0, "The pages swipe sideways")
        tap(last, "Open a page", expect: app.buttons["Back"])
        tap(app.buttons["Back"], "Back from the page", expect: settings)
        mark("Swipe back to the start"); page("Morning pages").swipeRight(velocity: .fast); pause(1)

        // The New note button, closed again, then the pen.
        let new = app.buttons["New note"], pen = app.buttons["Type a new note"]
        tap(new, "New note turns into the mic, with the pen above", expect: pen)
        check(app.buttons["Say a new note"].exists, "The blue button became the mic")
        pause(1)
        mark("Tap outside"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3)).tap()
        check(new.waitForExistence(timeout: 4), "A tap outside puts it back")
        tap(app.buttons["Edit"], "A top button answers straight after closing", expect: app.buttons["Done"])
        tap(app.buttons["Done"], "Done on Home, first time", expect: app.buttons["Edit"])
        tap(new, "New note again", expect: pen)
        let field = app.textFields.firstMatch
        tap(pen, "Pen opens a new note with a field", expect: field)
        check(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard is up without a second tap")
        if !app.keyboards.firstMatch.exists && field.exists { field.tap(); pause() }
        for item in ["Bread", "Oranges"] where field.exists {
            mark("Type \(item)")
            field.typeText(item)
            pause(0.4)
            field.typeText("\n")
            check(app.staticTexts[item].waitForExistence(timeout: 6), "\(item) landed in the list")
            pause(0.6)
        }
        let hide = app.buttons["Hide the keyboard"]
        if hide.exists { tap(hide, "Hide the keyboard", gone: app.keyboards.firstMatch) }
        if app.staticTexts["Bread"].exists {
            mark("Tick Bread"); app.staticTexts["Bread"].tap()
            check(any("1 done").waitForExistence(timeout: 4), "Bread is ticked")
            pause()
        }
        tap(back, "Back from the note", expect: settings)
        check(page("New list").waitForExistence(timeout: 3) && page("New list").frame.minX < 40, "The new note is the first page")
        pause(1)

        // Folders.
        let seeAll = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "See all"))
        mark("scroll"); app.swipeUp(velocity: .slow); pause()
        tap(seeAll.element(boundBy: max(0, seeAll.count - 1)), "See all folders", expect: app.staticTexts["Stacks"])
        tap(app.buttons["Edit"], "Edit on All folders", expect: app.buttons["Done"])
        let poems = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Poems, ")).firstMatch
        tap(poems, "Select the Poems folder", expect: any("1 stack selected"))
        tap(poems, "Let it go again", gone: any("1 stack selected"))
        tap(app.buttons["Done"], "Done on All folders", expect: app.buttons["Edit"])
        let lists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lists, ")).firstMatch
        tap(lists, "Open the Lists folder", expect: any("last changed"))
        pause(1)
        tap(app.buttons["List view"], "Switch to list")
        check(app.buttons["List view"].isSelected, "List view is on")
        tap(app.buttons["Box view"], "Switch to boxes")
        check(app.buttons["Box view"].isSelected, "Box view is on")
        tap(back, "Back from the folder", expect: app.staticTexts["Stacks"], gone: any("last changed"))

        // New folder.
        let name = app.textFields.firstMatch
        tap(app.buttons["New stack"], "New folder sheet", expect: app.buttons["Create"])
        pause(2.6)   // the band slides three times and stops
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
    func testSpeech() { speak(["-speechClip", "/tmp/xchilp-clip.wav"], hold: 8) }

    /// The same talk with no recogniser at all, for when the cloud phone has none. Must be labelled as simulated.
    func testSimulatedSpeech() { speak(["-speechWords", "Oat milk, eggs, tomatoes and coffee beans"], hold: 4) }

    func speak(_ how: [String], hold: TimeInterval) {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home"] + how
        app.launch()
        allowAlerts()
        let settings = app.buttons["Settings"], new = app.buttons["New note"]
        check(settings.waitForExistence(timeout: 20), "Home is up")
        pause(2)
        // Tap, talk hands-free, tap to stop.
        tap(new, "New note turns into the mic", expect: app.buttons["Say a new note"])
        tap(app.buttons["Say a new note"], "The mic listens", expect: app.buttons["Stop"])
        for w in ["milk", "eggs", "beans"] { check(any(w).waitForExistence(timeout: 20), "\(w) shows on the white while talking") }
        pause(0.8)
        tap(app.buttons["Stop"], "Tap to stop settles into a note", expect: app.buttons["Back"])
        check(app.staticTexts["Oat milk"].waitForExistence(timeout: 4), "Oat milk is a line in the new note")
        check(app.staticTexts["Eggs"].exists, "Eggs is a line in the new note")
        print("NOTE on screen: " + app.staticTexts.allElementsBoundByIndex.prefix(30).map { $0.label }.joined(separator: " | "))
        pause(1.2)
        tap(app.buttons["Back"], "Back from the spoken note", expect: settings)
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New list, ")).firstMatch
        check(first.waitForExistence(timeout: 3) && first.frame.minX < 40, "The spoken note is the first page")
        pause(1)
        // Hold from Home, let go to finish.
        mark("Hold to talk"); new.press(forDuration: hold)
        check(app.buttons["Back"].waitForExistence(timeout: 8), "Letting go settles into a note")
        check(app.staticTexts["Oat milk"].waitForExistence(timeout: 4), "The held words are in the note")
        pause(1.2)
        tap(app.buttons["Back"], "Back again", expect: settings)
        // Listening, then a change of mind.
        tap(new, "New note, third time", expect: app.buttons["Say a new note"])
        tap(app.buttons["Say a new note"], "Listening again", expect: app.buttons["Stop"])
        mark("Cancel"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25)).tap()
        check(new.waitForExistence(timeout: 5), "A tap outside cancels listening")
        check(!app.buttons["Back"].exists, "Cancelling makes no note")
        pause(1)
        tap(settings, "Settings answers after cancelling", expect: app.buttons["Close"])
        tap(app.buttons["Close"], "Settings closes", gone: app.buttons["Close"])
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }
}
