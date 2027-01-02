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
        // For a moment after a page has moved, a button is said to be as large as the screen. A finger would hit it; the test has to wait.
        for _ in 0..<12 where e.exists && e.frame.height > app.frame.height * 0.8 { pause(0.3) }
        // Always at its middle. When the test kit thinks something is out of reach, its own tap drags the page first, which opens whatever is under it.
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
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
        let row = page("Dinner for six").frame.midY / app.frame.height
        func across(_ a: CGFloat, _ b: CGFloat) { app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: row)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: b, dy: row)), withVelocity: 600, thenHoldForDuration: 0.1); pause(1) }
        let last = page("Sunday")
        for _ in 0..<5 where !(last.exists && last.frame.maxX <= wide + 60) { across(0.85, 0.15) }
        check(last.exists && last.frame.maxX <= wide + 60 && last.frame.minX >= 0, "The pages swipe sideways")
        tap(last, "Open a page", expect: app.buttons["Back"])
        pause(0.6)
        mark("Pull the note down")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.54, dy: 0.75)), withVelocity: 420, thenHoldForDuration: 0.05)
        check(settings.waitForExistence(timeout: 5) && !app.buttons["Note menu"].exists, "Pulling a note down closes it")
        pause()
        tap(last, "Open it again", expect: app.buttons["Back"])
        tap(app.buttons["Back"], "Back from the page", expect: settings)
        mark("Swipe back to the start"); for _ in 0..<3 { across(0.15, 0.9) }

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
        print("NOTE pen at \(pen.frame) hittable \(pen.isHittable), mic at \(app.buttons["Say a new note"].frame)")
        let field = app.textFields.firstMatch
        tap(pen, "Pen opens a new note with a field", expect: field)
        check(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard is up without a second tap")
        if !app.keyboards.firstMatch.exists && field.exists { field.tap(); pause() }
        for item in ["Bread", "Oranges"] where field.exists {
            mark("Type \(item)")
            field.typeText(item)
            pause(0.4)
            field.typeText("\n")
            check(any(item).waitForExistence(timeout: 6), "\(item) landed in the list")
            pause(0.6)
        }
        let hide = app.buttons["Hide the keyboard"]
        if hide.exists { tap(hide, "Hide the keyboard", gone: app.keyboards.firstMatch) }
        let bread = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Bread")).firstMatch
        if bread.exists {
            mark("Tick Bread"); bread.tap()
            check(any("1 done").waitForExistence(timeout: 4), "Bread is ticked")
            check(any("Ticked Bread").waitForExistence(timeout: 3), "The pill says what changed")
            pause()
            tap(app.buttons["Undo"], "Undo puts it back", expect: any("0 done"))
            mark("Tap the empty page to type"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
            check(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Tapping the page brings the keyboard")
            if hide.exists { tap(hide, "Hide the keyboard again", gone: app.keyboards.firstMatch) }
        }
        var title = named("Two typed items")
        // A title of the person's own.
        mark("Change the title"); app.staticTexts[title].tap()
        let heading = app.textFields["Title"]
        if heading.waitForExistence(timeout: 4) {
            pause(0.6)
            heading.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: title.count) + "Weekend shop\n")
            title = "Weekend shop"
            check(app.staticTexts[title].waitForExistence(timeout: 4), "A tap on the title changes it")
        } else { check(false, "A tap on the title changes it") }
        pause()
        tap(back, "Back from the note", expect: settings)
        check(page(title).waitForExistence(timeout: 3) && page(title).frame.minX < 40, "The new note is the first page")
        pause(1)

        // Folders.
        mark("scroll"); app.swipeUp(velocity: .slow); pause()
        tap(app.buttons["See all stacks"], "See all folders", expect: app.staticTexts["Stacks"])
        tap(app.buttons["Edit"], "Edit on All folders", expect: app.buttons["Done"])
        let poems = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Poems, ")).firstMatch
        tap(poems, "Select the Poems folder", expect: any("1 stack selected"))
        tap(poems, "Let it go again", gone: any("1 stack selected"))
        tap(app.buttons["Done"], "Done on All folders", expect: app.buttons["Edit"])
        let lists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lists, ")).firstMatch
        tap(lists, "Open the Lists folder", expect: any("last changed"))
        pause(1)
        let boxes = app.buttons["Boxes. Tap for lines"], lines = app.buttons["Lines. Tap for boxes"]
        if boxes.exists { tap(boxes, "The view button goes to lines", expect: lines); tap(lines, "And back to boxes", expect: boxes) }
        else { tap(lines, "The view button goes to boxes", expect: boxes) }
        mark("scroll"); app.swipeUp(velocity: .slow); pause(1.2); app.swipeDown(velocity: .fast); pause()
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
        let close = app.buttons["Close settings"]
        tap(settings, "Settings opens from the left", expect: close)
        pause(1)
        mark("scroll"); app.swipeUp(velocity: .slow); pause(1.4); app.swipeDown(velocity: .slow); pause()
        let toList = app.buttons["Back to settings"]
        tap(any("Text size"), "Text size opens", expect: toList)
        let slider = any("Note size")
        if slider.waitForExistence(timeout: 3) {
            // The words above it grow, so where the line is has to be asked each time.
            func at(_ x: CGFloat) -> XCUICoordinate { slider.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.97 - 40 / slider.frame.height)) }
            mark("Slide the size"); at(0.32).press(forDuration: 0.1, thenDragTo: at(0.9), withVelocity: 220, thenHoldForDuration: 0.3)
            check((slider.value as? String) == "Largest", "Sliding makes the note larger: \(slider.value ?? "")"); pause()
            at(0.88).press(forDuration: 0.1, thenDragTo: at(0.31), withVelocity: 260, thenHoldForDuration: 0.2)
            check((slider.value as? String) == "Default", "And back again: \(slider.value ?? "")"); pause()
        } else { check(false, "The size slider is there") }
        tap(toList, "Back to the list of settings", expect: close)
        tap(any("Haptics"), "Haptics opens", expect: app.switches.firstMatch)
        if app.switches.count > 2 { mark("A switch"); app.switches.element(boundBy: 2).coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); pause() }
        tap(toList, "Back from Haptics", expect: close)
        for (r, e) in [("Talk button", "Hold only"), ("What you can say", "Take it back"), ("Privacy", "Your voice"), ("Export notes", "A file for each note")] {
            tap(any(r), "\(r) opens", expect: any(e)); tap(toList, "Back from \(r)", expect: close)
        }
        mark("scroll to the end"); app.swipeUp(velocity: .slow); pause()
        check(any("2026 Xchilp").isHittable, "The end of Settings"); app.swipeDown(velocity: .slow); pause()
        tap(close, "Settings closes", gone: close)
        mark("Drag Settings in from the edge")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: 260, thenHoldForDuration: 0.1)
        check(close.waitForExistence(timeout: 4) && close.frame.minX > 5, "Settings follows a drag from the edge")
        pause()
        mark("Drag Settings out")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.7)), withVelocity: 300, thenHoldForDuration: 0.1)
        check(close.waitForNonExistence(timeout: 4), "A drag to the left closes it")
        pause()
        mark("scroll"); app.swipeDown(velocity: .slow); pause()
        tap(app.buttons["Edit"], "Edit on Home", expect: app.buttons["Done"])
        tap(app.buttons["Done"], "Done on Home", expect: app.buttons["Edit"])
        tap(app.buttons["See all recent notes"], "See all recent", expect: any("newest first"))
        tap(app.buttons["Edit"], "Edit on Recent notes", expect: app.buttons["Select all"])
        tap(any("Dinner for six"), "Select a note", expect: any("1 note selected"))
        tap(app.buttons["Done"], "Done on Recent notes", expect: app.buttons["Edit"])
        tap(back, "Back from Recent", expect: settings)
        tap(any("Search anything"), "Search listens", expect: app.buttons["Type instead"])
        let type = app.buttons["Type instead"]
        if type.waitForExistence(timeout: 2) { tap(type, "Type instead", expect: app.keyboards.firstMatch) }
        let find = app.textFields.firstMatch
        if find.waitForExistence(timeout: 4) {
            mark("Type a search"); find.typeText("deposit")
            check(any("Call notes").waitForExistence(timeout: 4), "The note with the word comes up")
            pause(1.4)
            tap(any("Call notes"), "Open what was found", expect: app.buttons["Note menu"])
            tap(back, "Back to the search", expect: any("Clear search"))
        }
        tap(back, "Back from Search", expect: settings)

        // The system gesture: swipe from the left edge.
        tap(app.buttons["See all recent notes"], "See all recent again", expect: any("newest first"))
        mark("Swipe back")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        check(settings.waitForExistence(timeout: 4), "Swipe from the edge goes back")
        check(app.state == .runningForeground, "The app is still running")
        pause(1.5)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// Waits until a new note has been given its own title. The title.
    func named(_ what: String) -> String {
        for new in ["New list", "New note"] { _ = app.staticTexts[new].waitForNonExistence(timeout: 14) }
        pause(0.6)
        let t = app.staticTexts.firstMatch.label
        print("NOTE \(what) is called “\(t)”")
        check(!["New list", "New note", ""].contains(t) && t.count <= 40 && t.split(separator: " ").count <= 6, "\(what): a short title of its own")
        return t
    }

    func open(_ screen: String, _ more: [String] = []) {
        app.terminate()
        app.launchArguments = ["-onboarded", "YES", "-screen", screen] + more
        app.launch()
        allowAlerts(2)
        pause(1.2)
    }

    /// Notes in every format, a table that goes on by voice, and something said for a note that is not on screen.
    func testFormats() {
        let back = app.buttons["Back"], settings = app.buttons["Settings"], stop = app.buttons["Stop"]
        open("formats")
        check(any("What stayed with me").waitForExistence(timeout: 15), "The formats are on the page")
        pause(2)
        tap(app.buttons["Note menu"], "The note's menu", expect: app.buttons["What you can say"])
        tap(app.buttons["What you can say"], "What you can say", expect: any("Just say it"))
        pause(1.5)
        mark("Close it"); pullDown(0.1); pause()
        open("formatLists")
        check(any("Two chairs from upstairs").waitForExistence(timeout: 15), "The lists are on the page")
        pause(1.5)
        mark("Tick a line"); any("Two chairs from upstairs").tap()
        check(any("Ticked Two chairs").waitForExistence(timeout: 4), "A tap ticks a line in a written note"); pause()
        mark("Open what is folded"); app.swipeUp(velocity: .slow); pause(0.5); any("Old set list").tap()
        check(any("Three").waitForExistence(timeout: 4), "A folded heading opens"); pause()

        let row = "Add hey now, one minute eleven, the pause before the second verse"
        open("table", ["-speechWords", row])
        check(any("peekaboo").waitForExistence(timeout: 15), "The table is on the page"); pause(1.2)
        tap(app.buttons["Keep talking"], "Say another row", expect: stop)
        pause(4)
        tap(stop, "Stop", gone: stop)
        check(any("hey now").waitForExistence(timeout: 5) && any("1:11").exists, "The row is in the table, with its time"); pause(2)

        open("table", ["-speechWords", "In my TTG notes, " + row.lowercased()])
        tap(back, "Back to Home", expect: settings)
        tap(app.buttons["New note"], "New note", expect: app.buttons["Say a new note"])
        tap(app.buttons["Say a new note"], "Say it for another note", expect: stop)
        check(any("Goes to").waitForExistence(timeout: 8), "It says which note it goes to")
        pause(4)
        tap(stop, "Stop", expect: app.buttons["Note menu"])
        check(any("hey now").waitForExistence(timeout: 5) && any("TTG notes").exists, "It went to that note"); pause(1.5)

        // A list that is given a heading by voice, and put back.
        open("home", ["-speechWords", "Smaller heading, drinks"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Grocery list")).firstMatch, "Open a list", expect: back)
        tap(app.buttons["Keep talking"], "Give it a heading", expect: stop)
        pause(2.4)
        tap(stop, "Stop", gone: stop)
        check(any("Drinks").waitForExistence(timeout: 5) && !any("Smaller heading").exists, "The heading is there"); pause(1.4)
        tap(app.buttons["Undo"], "Undo makes it a list again", gone: any("Drinks"))
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// What is said is understood from what is on screen, by the real cloud, and goes back in one step. The words are given, not heard.
    func testBrain() {
        let back = app.buttons["Back"], settings = app.buttons["Settings"], stop = app.buttons["Stop"], talk = app.buttons["Keep talking"], undo = app.buttons["Undo"]
        func note(_ t: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t)).firstMatch }
        func seen(_ what: String) { print("NOTE \(what): " + app.staticTexts.allElementsBoundByIndex.prefix(26).map { $0.label }.joined(separator: " | ")) }
        func here(_ secs: Double, _ expect: String, _ what: String) { tap(talk, "Say it", expect: stop); pause(secs); tap(stop, "Stop", gone: stop); check(any(expect).waitForExistence(timeout: 14), what); pause(1) }
        func there(_ secs: Double, _ expect: XCUIElement, _ what: String) {
            tap(app.buttons["New note"], "New note", expect: app.buttons["Say a new note"]); tap(app.buttons["Say a new note"], "Say it", expect: stop)
            pause(secs)
            // A plain order is carried out while the mic is still on, and the white goes; then the pill is the way to stop.
            if stop.exists { tap(stop, "Stop") }
            else { let pill = app.descendants(matching: .any)["Listening"].firstMatch; if pill.waitForExistence(timeout: 2) { mark("Stop, from the pill"); pill.tap(); pause(0.8) } }
            check(expect.waitForExistence(timeout: 14), what); pause(0.3)
        }
        open("home", ["-speechTurns", "the instructions said open the box and remove the battery first||call this supplier deposit"])
        tap(note("Call notes"), "Open a written note", expect: talk)
        here(4.4, "remove the battery first", "Words that only sound like an order are written down")
        here(2.4, "Renamed to Supplier deposit", "The note is given a name"); check(app.staticTexts["Supplier deposit"].exists, "And carries it"); seen("note")

        open("home", ["-speechTurns", "we are out of butter, and get two tins of tomatoes||remove the last two||delete the packing list||what did I say about the deposit"])
        tap(note("Grocery list"), "Open the list", expect: talk)
        here(4, "Tomatoes", "Two things are understood from ordinary talk")
        check(any("Butter").exists, "Butter is on the list too"); seen("list")
        tap(undo, "Undo takes back both", gone: any("Butter"))
        check(!any("Tomatoes").exists, "Both are gone again")
        here(2.4, "Removed", "Counting is done right"); seen("list")
        tap(undo, "Undo")
        tap(back, "Back to Home", expect: settings)
        there(2.6, any("Deleted Packing list"), "A note is deleted from Home")
        tap(undo, "Undo on Home", gone: any("Deleted Packing list"))
        there(3.6, any("Supplier wants"), "A question finds the note")

        open("home", ["-speechTurns", "new stack called gym and put a list in it called week one with squats, rows and press ups||delete the dealer call"])
        there(6, any("Week one"), "A stack and a list in it, in one go"); seen("stack")
        tap(back, "Back to Home again", expect: settings)
        there(2.6, any("?"), "It asks when it could mean several"); seen("asked")

        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// The first shelf, what stands on it, and shelves with something on them.
    func testShelves() {
        let back = app.buttons["Back"], settings = app.buttons["Settings"]
        open("home")
        check(settings.waitForExistence(timeout: 20), "Home is up")
        mark("scroll"); app.swipeUp(velocity: .slow); pause()
        tap(any("Make a case"), "Make a case", expect: app.buttons["Make it"])
        let name = app.textFields.firstMatch
        check(name.waitForExistence(timeout: 4), "The name field is there")
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { name.tap(); pause(0.4) }
        if app.keyboards.firstMatch.exists { name.typeText("Church") } else { name.tap(); pause(0.5); name.typeText("Church") }
        pause()
        tap(app.buttons["Make it"], "Make it", expect: any("Nothing on it yet"))
        tap(app.buttons["Choose stacks"], "Choose stacks", expect: any("In Church"))
        for s in ["Journal", "Poems"] { mark("Put \(s) on it"); app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", s + ", ")).firstMatch.tap(); pause(0.6) }
        mark("Close the sheet"); pullDown(0.52); pause()
        check(any("2 stacks").waitForExistence(timeout: 4), "Two stacks are in the case"); pause()
        tap(back, "Back from the case", expect: settings)
        app.swipeUp(velocity: .slow); pause(1)
        check(app.buttons["Church, 2 stacks"].waitForExistence(timeout: 4), "The case is on Home"); pause(1.5)
        open("shelves")
        mark("scroll"); app.swipeUp(velocity: .slow); pause(1.5)
        tap(app.buttons["Work, 2 stacks"], "Open a case", expect: any("Hungkee"))
        pause(1.2)
        tap(back, "Back from it", expect: settings)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// Seven months of notes: every main page full, the example notes taken away and put back from Settings.
    func testMonths() {
        let back = app.buttons["Back"], settings = app.buttons["Settings"]
        open("months")
        check(settings.waitForExistence(timeout: 20), "Home is up")
        check(any("TTG notes").waitForExistence(timeout: 6), "The pinned notes are there"); pause(1.5)
        mark("scroll"); app.swipeUp(velocity: .slow); pause(1.2)
        let music = app.buttons["Music, 4 stacks"]
        if !music.isHittable { app.swipeUp(velocity: .slow); pause(1.2) }
        check(music.exists, "The cases stand on Home"); pause(1.5)
        tap(music, "Open Music", expect: any("Listening")); pause(1.5)
        tap(back, "Back from Music", expect: settings)
        tap(app.buttons["See all cases"], "All cases", expect: any("6 cases")); pause(1.8)
        tap(back, "Back from the case", expect: settings)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); pause(0.8)
        tap(settings, "Settings", expect: any("Example notes"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Example notes'")).firstMatch, "Example notes", expect: any("Show example notes")); pause(0.8)
        let sw = app.switches.firstMatch
        mark("Turn them off"); sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); pause(1.4)
        check((sw.value as? String) == "0" || any("Off").exists, "They are off"); pause(0.6)
        mark("Turn them on"); sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); pause(1.2)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// Pulls a sheet down by its top edge, as a finger does. 
    func pullDown(_ y: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)), withVelocity: 1200, thenHoldForDuration: 0)
    }

    /// A recorded voice goes in where the microphone would, and the words must land. Real recogniser.
    func testSpeech() { speak(["-speechClip", "/tmp/xchilp-clip.wav"], hold: 8) }

    /// Talk, stop, talk again, many times over, from Home and inside a note. The app must still be there each time.
    /// The words are given: a cloud phone has no speech engine, so this cannot catch a crash inside Apple's own.
    func testTalkAgain() {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home", "-speechWords", "Oat milk, eggs, tomatoes and coffee beans"]
        app.launch(); allowAlerts()
        let settings = app.buttons["Settings"], new = app.buttons["New note"], stop = app.buttons["Stop"], talk = app.buttons["Keep talking"], back = app.buttons["Back"]
        check(settings.waitForExistence(timeout: 20), "Home is up"); pause(2)
        for n in 1...4 {
            tap(new, "Talk \(n): New note", expect: app.buttons["Say a new note"])
            tap(app.buttons["Say a new note"], "Talk \(n): it listens", expect: stop)
            pause(n % 2 == 0 ? 1.2 : 5.5)
            if stop.exists { tap(stop, "Talk \(n): stop", gone: stop) }
            pause(1.5)
            check(app.state == .runningForeground, "The app is still there after talk \(n)")
            if talk.waitForExistence(timeout: 3) {
                tap(talk, "Talk \(n), again in the note", expect: stop); pause(3.5)
                if stop.exists { tap(stop, "Stop in the note", gone: stop) }
                check(app.state == .runningForeground, "The app is still there after the second talk in note \(n)")
            }
            if back.exists { tap(back, "Back from note \(n)", expect: settings) }
        }
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    /// The same talk with no recogniser at all, for when the cloud phone has none. Must be labelled as simulated.
    func testSimulatedSpeech() { speak(["-speechWords", "Oat milk, eggs, tomatoes and coffee beans"], hold: 4) }

    /// Bugs 1 and 2 from his phone (2 Jan): a title said into the New note screen names a poem, and lines stay lines;
    /// "open a new note" said there opens one at once, with the mic still on.

    /// New note, then the mic, with one more try when the first tap landed beside the button while Home was still settling.
    func openTheMic() {
        let new = app.buttons["New note"], say = app.buttons["Say a new note"]
        for _ in 0..<12 where !new.isHittable { pause(0.3) }
        tap(new, "New note turns into the mic", expect: say)
        if !say.exists {
            if any("Type instead").exists || app.buttons["Back"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap(); pause(1) }
            failures.removeAll { $0.hasPrefix("New note turns into the mic") }
            tap(new, "New note turns into the mic, again", expect: say)
        }
        tap(say, "The mic listens", expect: app.buttons["Stop"])
    }

    func testPoemByTitle() {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home", "-speechWords", "The title of this note is poems|The place where we met|Was never ours to keep"]
        app.launch()
        allowAlerts()
        let settings = app.buttons["Settings"], new = app.buttons["New note"]
        check(settings.waitForExistence(timeout: 20), "Home is up")
        pause(2)
        openTheMic()
        check(any("keep").waitForExistence(timeout: 30), "The last line shows on the white")
        pause(1)
        tap(app.buttons["Stop"], "Stop settles it into a note", expect: app.buttons["Back"])
        check(any("Poems").waitForExistence(timeout: 4), "The note is called Poems")
        check(any("The place where we met").waitForExistence(timeout: 4), "The first line is a line")
        check(any("Was never ours to keep").exists, "And the second")
        print("NOTE on screen: " + app.staticTexts.allElementsBoundByIndex.prefix(30).map { $0.label }.joined(separator: " | "))
        pause(4)
        check(any("Poems").exists, "The title stays Poems")
        tap(app.buttons["Back"], "Back home", expect: settings)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

    func testOpenANewNote() {
        app.launchArguments = ["-onboarded", "YES", "-screen", "home", "-speechWords", "Open a new note|First thing to remember"]
        app.launch()
        allowAlerts()
        let settings = app.buttons["Settings"], new = app.buttons["New note"]
        check(settings.waitForExistence(timeout: 20), "Home is up")
        pause(2)
        openTheMic()
        check(app.buttons["Back"].waitForExistence(timeout: 20), "A note opened the moment it was asked for")
        check(any("First thing to remember").waitForExistence(timeout: 20), "The next words went into it")
        pause(1.5)
        if app.buttons["Stop"].exists { tap(app.buttons["Stop"], "Stop") }
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }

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
        check(any("Oat milk").waitForExistence(timeout: 4), "Oat milk is a line in the new note")
        check(any("Eggs").exists, "Eggs is a line in the new note")
        let title = named("The spoken list")
        print("NOTE on screen: " + app.staticTexts.allElementsBoundByIndex.prefix(30).map { $0.label }.joined(separator: " | "))
        pause(1.2)
        tap(app.buttons["Back"], "Back from the spoken note", expect: settings)
        let first = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ", ")).firstMatch
        check(first.waitForExistence(timeout: 3) && first.frame.minX < 40, "The spoken note is the first page")
        pause(1)
        // Hold from Home, let go to finish.
        mark("Hold to talk"); new.press(forDuration: hold)
        check(app.buttons["Back"].waitForExistence(timeout: 8), "Letting go settles into a note")
        check(any("Oat milk").waitForExistence(timeout: 4), "The held words are in the note")
        pause(1.2)
        tap(app.buttons["Back"], "Back again", expect: settings)
        // Listening, then a change of mind.
        tap(new, "New note, third time", expect: app.buttons["Say a new note"])
        tap(app.buttons["Say a new note"], "Listening again", expect: app.buttons["Stop"])
        mark("Cancel"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25)).tap()
        check(new.waitForExistence(timeout: 5), "A tap outside cancels listening")
        check(!app.buttons["Back"].exists, "Cancelling makes no note")
        pause(1)
        tap(settings, "Settings answers after cancelling", expect: app.buttons["Close settings"])
        tap(app.buttons["Close settings"], "Settings closes", gone: app.buttons["Close settings"])
        // Ask Search out loud.
        tap(any("Search anything"), "Search listens", expect: app.buttons["Stop"])
        pause(Double(min(hold, 7)))
        if app.buttons["Stop"].exists { tap(app.buttons["Stop"], "Stop asking", expect: app.buttons["Ask again"]) }
        print("NOTE search: " + app.staticTexts.allElementsBoundByIndex.prefix(12).map { $0.label }.joined(separator: " | "))
        pause(1.5)
        tap(app.buttons["Back"], "Back from the spoken search", expect: settings)
        mark("end")
        XCTAssert(failures.isEmpty, "Did not work: " + failures.joined(separator: "; "))
    }
}
