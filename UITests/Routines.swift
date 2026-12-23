import XCTest

@MainActor final class Routines: XCTestCase {
    private var app: XCUIApplication!
    private func open(_ scenario: String? = nil, minute: Int = 750) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["BRUSH_TEST_SUITE"] = UUID().uuidString
        if scenario != "live" { app.launchEnvironment["BRUSH_TEST_MINUTE"] = String(minute) }
        if scenario == "overnight" || scenario == "mirrorReset" {
            app.launchEnvironment["BRUSH_TEST_SECOND"] = "47"
        }
        app.launchEnvironment["BRUSH_TEST_DATA"] = scenario
        app.launchEnvironment["BRUSH_TEST_HARDWARE"] = "1"
        if scenario == "redirect" || scenario == "reminderOpen" || scenario == "legacyMirror" {
            app.launchEnvironment["BRUSH_TEST_TAB"] = "Stats"
        }
        app.launch()
        if scenario == "consent" { return }
        #if targetEnvironment(simulator)
        // Dismiss only a prompt left by an earlier isolated simulator run.
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let prompt = system.alerts.firstMatch
        if prompt.exists && prompt.label.contains("Off Pillow") {
            if prompt.label.localizedCaseInsensitiveContains("motion") {
                let decline = prompt.buttons.matching(
                    NSPredicate(format: "label CONTAINS[c] 'allow' AND label != 'Allow'")
                ).firstMatch
                if decline.exists { decline.tap() }
            } else if prompt.label.localizedCaseInsensitiveContains("notifications") {
                let allow = prompt.buttons["Allow"].firstMatch
                if allow.exists { allow.tap() }
            }
        }
        #endif
        visible(app.buttons["Settings"])
    }
    private func visible(_ e: XCUIElement, _ file: StaticString = #filePath, line: UInt = #line) {
        if !e.waitForExistence(timeout: 9) {
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screenshot.name = "Missing UI"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            print(app.debugDescription.prefix(11000))
            XCTFail("Missing \(e)", file: file, line: line)
        }
    }
    private func tap(_ title: String, _ file: StaticString = #filePath, line: UInt = #line) {
        if title.hasPrefix("tab.") {
            let tabName =
                title == "tab.Routines" ? "Plan" : title == "tab.Today" ? "Wake" : String(title.dropFirst(4))
            let tab = app.tabBars.buttons[tabName].firstMatch
            visible(tab, file, line: line)
            tab.tap()
            return
        }
        let b = app.buttons[title].firstMatch
        visible(b, file, line: line)
        b.tap()
    }
    // The quick-pick buttons also say "Dawn" and "Night". Check the phase of
    // the displayed scene, not a button that exists throughout playback.
    private func expectPhase(
        _ name: String, timeout: Double = 7, _ file: StaticString = #filePath, line: UInt = #line
    ) {
        let phase = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'daylightPhase' AND label == %@", name)
        ).firstMatch
        XCTAssertTrue(phase.waitForExistence(timeout: timeout), "Expected \(name)", file: file, line: line)
    }
    func testWakePlanAndRehearsal() {
        open("due", minute: 385)
        tap("wake.plan")
        visible(app.navigationBars["Wake plan"])
        tap("Walk")
        tap("wake.try")
        tap("Start walking")
        tap("Fixture finish")
        visible(app.staticTexts["Task preview · Photo"])
        tap("End rehearsal")
        tap("wake.save")
        visible(app.buttons["Begin walk"])
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
        tap("Begin walk")
        tap("Start walking")
        tap("Fixture steps")
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
        tap("Fixture finish")
        visible(app.buttons["Take a selfie"])
        XCTAssertFalse(app.buttons["Add note"].exists)
    }
    func testScanAndFinish() {
        open("manualScan", minute: 385)
        tap("Go to scanner")
        tap("Scan code")
        tap("Fixture wrong code")
        visible(app.staticTexts["That’s a different code. Try the paired one."])
        tap("Fixture paired code")
        tap("Mark complete")
        visible(app.buttons["Add note"])
        tap("Routine options")
        tap("Undo check-in")
        tap("Undo")
        visible(app.buttons["Go to scanner"])
    }
    func testTravelFallback() {
        open("manualScan", minute: 385)
        tap("Go to scanner")
        tap("Away from home? Walk 20 steps")
        tap("Start walking")
        tap("Fixture steps")
        XCTAssertFalse(app.buttons["Mark complete"].exists)
        tap("Fixture finish")
        tap("Mark complete")
        tap("tab.History")
        let label = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Travel walk'"))
            .firstMatch
        visible(label)
    }
    func testFollowUpFromStats() {
        open("reminderOpen", minute: 392)
        visible(app.staticTexts["Still up?"])
        visible(app.buttons["Went back to bed"])
        visible(app.buttons["Stayed up"])
        XCTAssertTrue(app.tabBars.buttons["Wake"].isSelected)
        XCTAssertFalse(app.buttons["Mark complete"].exists)
    }
    func testFollowUp() {
        open("followed", minute: 392)
        visible(app.staticTexts["Still up?"])
        tap("Stayed up")
        XCTAssertFalse(app.buttons["Went back to bed"].exists)
        tap("tab.Stats")
        visible(app.staticTexts["Stayed up"])
        visible(app.staticTexts["Back to bed"])
    }
    func testAppActivityEmpty() {
        open("done", minute: 1040)
        tap("tab.Stats")
        tap("stats.apps")
        visible(app.staticTexts["What do you reach for first?"])
        tap("Connect with Shortcuts")
        visible(app.navigationBars["Connect app activity"])
        tap("TikTok")
        visible(app.staticTexts["App → TikTok → Is Opened"])
        tap("Done")
        tap("Done")
        visible(app.buttons["stats.apps"])
    }
    func testAppActivityTable() {
        open("activity", minute: 1240)
        tap("tab.Stats")
        tap("stats.apps")
        visible(app.staticTexts["82"])
        visible(app.staticTexts["15 before a check"])
        visible(app.staticTexts["2h 42m"])
        tap("Review opens")
        visible(app.navigationBars["Recorded opens"])
        visible(
            app.descendants(matching: .any).matching(
                NSPredicate(format: "label == '67' OR value == '67' OR label CONTAINS 'Matched closes'")
            ).firstMatch)
        app.navigationBars["Recorded opens"].buttons.firstMatch.tap()
        let ranges = app.segmentedControls["activity.range"].firstMatch
        visible(ranges)
        ranges.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        visible(app.staticTexts["133"])
        ranges.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.5)).tap()
        visible(app.staticTexts["82"])
        app.swipeUp()
        app.swipeUp()
        tap("Delete app activity")
        tap("Delete recorded events")
        visible(app.staticTexts["What do you reach for first?"])
    }
    func testStablePlanFilters() {
        open("done", minute: 950)
        tap("tab.Routines")
        let picker = app.segmentedControls["plan.filter"].firstMatch
        let wake = app.buttons["plan.wake"].firstMatch
        visible(picker)
        visible(wake)
        let top = picker.frame.minY
        let rowTop = wake.frame.minY
        XCTAssertGreaterThan(rowTop, picker.frame.maxY)
        for title in ["Due now", "Paused", "All", "Due now"] {
            picker.buttons[title].firstMatch.tap()
            if title == "Due now" {
                visible(app.staticTexts["Nothing due right now"])
            } else if title == "Paused" {
                visible(app.staticTexts["No paused routines"])
            } else {
                visible(app.buttons["Manage Brush your teeth"])
            }
            XCTAssertTrue(picker.buttons[title].firstMatch.isSelected)
            XCTAssertEqual(picker.frame.minY, top, accuracy: 1)
            XCTAssertTrue(wake.isHittable)
            XCTAssertEqual(wake.frame.minY, rowTop, accuracy: 1)
            XCTAssertTrue(app.tabBars.buttons["Plan"].firstMatch.isSelected)
        }
        wake.tap()
        visible(app.navigationBars["Wake plan"])
        tap("Cancel")
        visible(app.staticTexts["Nothing due right now"])
        XCTAssertTrue(app.tabBars.buttons["Plan"].firstMatch.isSelected)
    }
    func testNativeTabBar() {
        open("history", minute: 780)
        let tabs = app.tabBars.firstMatch
        visible(tabs)
        for name in ["Wake", "Plan", "Stats", "History"] { visible(tabs.buttons[name].firstMatch) }
        XCTAssertTrue(tabs.buttons["Wake"].firstMatch.isSelected)
        tap("tab.Routines")
        visible(app.buttons["plan.wake"])
        tap("tab.Stats")
        visible(app.buttons["stats.apps"])
        tap("tab.History")
        visible(app.buttons["Previous month"])
        tap("Previous month")
        visible(app.buttons["Today"])
        tap("tab.History")
        visible(app.staticTexts["Today"])
        XCTAssertFalse(app.buttons["Today"].exists)
        tap("tab.Today")
        visible(app.descendants(matching: .any)["Preview daylight, Midday"].firstMatch)
        XCTAssertTrue(tabs.buttons["Wake"].firstMatch.isSelected)
        XCTAssertTrue(app.buttons["Add routine"].firstMatch.isHittable)
    }
    func testGlassTabDrag() async throws {
        open("many", minute: 780)
        let tabs = app.tabBars.firstMatch
        visible(tabs)
        let home = tabs.buttons["Wake"].firstMatch
        let stats = tabs.buttons["Stats"].firstMatch
        let plan = tabs.buttons["Plan"].firstMatch
        let history = tabs.buttons["History"].firstMatch
        XCTAssertTrue(home.isSelected)
        func slide(_ source: XCUIElement, _ destination: XCUIElement) {
            let middle = CGVector(dx: 0.5, dy: 0.49)
            source.coordinate(withNormalizedOffset: middle).press(
                forDuration: 0.33,
                thenDragTo: destination.coordinate(withNormalizedOffset: middle),
                withVelocity: XCUIGestureVelocity(rawValue: 148), thenHoldForDuration: 0.18)
        }
        print("OffPillowNativeDragBegin")
        try await Task.sleep(for: .milliseconds(1250))
        slide(home, stats)
        visible(app.buttons["stats.apps"])
        XCTAssertTrue(stats.isSelected)
        slide(stats, plan)
        visible(app.buttons["plan.wake"])
        slide(plan, history)
        visible(app.buttons["Previous month"])
        slide(history, home)
        XCTAssertTrue(home.isSelected)
        visible(app.buttons["wake.plan"])
        try await Task.sleep(for: .milliseconds(600))
        print("OffPillowNativeDragEnd")
    }
    func testActionContracts() {
        open("contracts", minute: 394)
        tap("Run action checks")
        visible(app.staticTexts["Action and reminder checks passed"])
        tap("OK")
    }
    func testMirrorMigrationAndRedirect() {
        open("legacyMirror", minute: 1170)
        visible(app.buttons["Verify WHOOP Journal"])
        XCTAssertFalse(app.buttons["Take mirror photo"].exists)
        open("journalDone", minute: 1170)
        visible(app.buttons["Take mirror photo"])
        visible(app.buttons["Edit Bathroom mirror"])
        XCTAssertTrue(app.buttons["Take mirror photo"].isHittable)
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
        XCTAssertFalse(app.buttons["Brushing guide, 2 min"].exists)
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'late' OR label CONTAINS[c] 'Goal by'"))
                .firstMatch.exists)
        tap("Take mirror photo")
        visible(app.alerts.firstMatch)
        tap("OK")
        visible(app.buttons["Take mirror photo"])
        tap("wake.plan")
        visible(app.navigationBars["Wake plan"])
        app.swipeUp()
        visible(app.staticTexts["No deadline"])
        XCTAssertFalse(app.staticTexts["First check within"].exists)
        tap("wake.save")
        visible(app.buttons["Take mirror photo"])
        tap("Edit Bathroom mirror")
        visible(app.staticTexts["Back camera"])
        XCTAssertFalse(app.staticTexts["Brushing guide"].exists)
        app.swipeUp()
        XCTAssertFalse(app.staticTexts["Finish within"].exists)
        tap("Cancel")
    }
    func testMirrorMorningReset() {
        open("mirrorReset", minute: 359)
        visible(app.staticTexts["Instagram and TikTok available"])
        XCTAssertFalse(app.buttons["Take mirror photo"].exists)
        XCTAssertFalse(app.buttons["Verify WHOOP Journal"].exists)
        XCTAssertTrue(app.buttons["Verify WHOOP Journal"].waitForExistence(timeout: 21))
        XCTAssertFalse(app.staticTexts["Instagram and TikTok available"].exists)
    }
    func testWHOOPAfterMirror() {
        open("mirrorDone", minute: 660)
        visible(app.buttons["Verify WHOOP Journal"])
        XCTAssertFalse(app.buttons["Mark complete"].exists)
        tap("Verify WHOOP Journal")
        visible(app.navigationBars["WHOOP Journal"])
        visible(app.buttons["Save Check WHOOP to Files"])
        app.swipeUp()
        visible(app.buttons["Choose existing screenshot"])
        tap("Close")
        visible(app.buttons["Verify WHOOP Journal"])
    }
    func testMirrorAlarmSetup() {
        open("newMirror", minute: 660)
        tap("wake.plan")
        let alarm = app.switches["Wake alarm"].firstMatch
        visible(alarm)
        alarm.switches.firstMatch.exists ? alarm.switches.firstMatch.tap() : alarm.tap()
        visible(app.staticTexts["No snooze"])
        let info = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Ringtone and Alerts'")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 3))
    }
    func testFirstMirrorMorning() {
        open("newMirror", minute: 340)
        visible(app.buttons["Edit schedule"])
        XCTAssertFalse(app.buttons["Take mirror photo"].exists)
        open("newMirror", minute: 360)
        visible(app.buttons["Verify WHOOP Journal"])
        XCTAssertFalse(app.buttons["Take mirror photo"].exists)
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
    }
    func testRecapPrivacy() {
        open("recapTest", minute: 410)
        tap("Run private checks")
        visible(app.staticTexts["Private checks passed"])
        tap("OK")
        tap("Mirror recap")
        visible(app.staticTexts["1 of 2"])
        app.swipeUp()
        tap("Play timelapse")
        visible(app.staticTexts["2 of 2"])
        tap("Pause timelapse")
        tap("Delete all mirror photos")
        tap("Delete all photos")
        visible(app.staticTexts["No photos yet"])
    }
    func testBalanceAcrossRelaunch() {
        open("render3", minute: 434)
        let value = app.staticTexts["wake.balance"]
        visible(value)
        XCTAssertEqual(value.label, "3 minutes, 42 seconds")
        app.terminate()
        app.launchEnvironment["BRUSH_TEST_DATA"] = "resume"
        app.launch()
        visible(value)
        XCTAssertEqual(value.label, "3 minutes, 42 seconds")
        visible(app.buttons["Verify WHOOP Journal"])
    }
    func testConsentAndSettings() {
        open("consent", minute: 411)
        visible(app.buttons["recap.decline"])
        tap("recap.decline")
        visible(app.buttons["Verify WHOOP Journal"])
        tap("Mirror recap")
        visible(app.navigationBars["Mirror recap"])
        visible(app.staticTexts["No photos yet"])
        tap("Done")
        visible(app.buttons["Verify WHOOP Journal"])
    }
    func testFinishedSequence() {
        open("bothDone", minute: 660)
        visible(app.staticTexts["Morning complete"])
        XCTAssertFalse(app.buttons["Verify WHOOP Journal"].exists)
        XCTAssertFalse(app.buttons["Take mirror photo"].exists)
    }
    func testSecondAllowanceAndPrivacyChoice() {
        open("journalDone", minute: 434)
        let value = app.staticTexts["wake.balance"]
        visible(value)
        XCTAssertEqual(value.label, "2 minutes, 0 seconds")
        visible(app.staticTexts["Step 2 of 2"])
        visible(app.buttons["Take mirror photo"])
        visible(app.staticTexts["Discarded after verification"])
        tap("Mirror recap")
        let toggle = app.switches["Keep new mirror photos"].firstMatch
        visible(toggle)
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        tap("Done")
        visible(app.staticTexts["Private recap is on"])
        app.terminate()
        app.launchEnvironment["BRUSH_TEST_DATA"] = "resume"
        app.launch()
        visible(app.staticTexts["Private recap is on"])
        XCTAssertEqual(value.label, "2 minutes, 0 seconds")
        XCTAssertFalse(app.buttons["Verify WHOOP Journal"].exists)
    }
    func testHome() {
        open("due", minute: 390)
        visible(app.staticTexts["Time to get up"])
        visible(app.buttons["Take a selfie"])
        tap("Take a selfie")
        visible(app.alerts.firstMatch)
        tap("OK")
        tap("Brushing guide, 2 min")
        visible(app.staticTexts["Upper right"])
        tap("Pause")
        visible(app.buttons["Resume"])
        tap("Resume")
        tap("Close timer")
        tap("Settings")
        tap("Customize daylight")
        tap("Dusk")
        expectPhase("Sunset")
        tap("Save daylight")
    }
    func testCustomRoutine() {
        open()
        tap("Add routine")
        let field = app.descendants(matching: .any)["routineName"].firstMatch
        visible(field)
        field.tap()
        field.typeText("Water the basil")
        field.typeText("\n")
        tap("Check-in")
        visible(app.staticTexts["Tap once to mark this routine complete."])
        tap("Save")
        tap("Mark complete")
        visible(app.buttons["Add note"])
        tap("Add note")
        let note = app.descendants(matching: .any)["checkInNote"].firstMatch
        visible(note)
        note.tap()
        note.typeText("Kitchen windowsill")
        tap("Save")
        visible(app.buttons["Edit note"])
        app.terminate()
        app.launch()
        tap("tab.History")
        visible(app.staticTexts["Kitchen windowsill"])
        tap("tab.Routines")
        tap("Open Water the basil")
        tap("Routine options")
        tap("Undo check-in")
        tap("Undo")
        visible(app.buttons["Mark complete"])
        tap("Edit Water the basil")
        app.swipeUp()
        tap("Delete routine")
        tap("Delete")
        XCTAssertFalse(app.buttons["Edit Water the basil"].waitForExistence(timeout: 1))
    }
    func testStatsAndHistory() {
        open("history")
        tap("tab.Stats")
        visible(app.buttons["chartMetric"])
        tap("30 days")
        tap("90 days")
        tap("All")
        tap("Filter routines")
        tap("Read")
        tap("How stats work")
        visible(app.navigationBars["How stats work"])
        tap("Done")
        tap("tab.History")
        tap("Previous month")
        tap("Next month")
        tap("tab.Routines")
        tap("Manage Read")
        tap("Duplicate")
        visible(app.navigationBars["New routine"])
        tap("Cancel")
        tap("Manage Read")
        tap("Pause routine")
        tap("Paused")
        tap("Manage Read")
        tap("Resume routine")
    }
    func testReadyTimer() {
        open("short")
        tap("Start 4 sec timer")
        visible(app.buttons["Finish timer"])
        tap("Finish timer")
        visible(app.buttons["Add note"])
        tap("tab.Stats")
        visible(app.staticTexts["100%"])
    }
    func testNight() {
        open("done", minute: 1360)
        visible(app.staticTexts["Good night"])
        visible(app.buttons["Add note"])
        tap("Routine options")
        tap("View stats")
        visible(app.staticTexts["100%"])
    }
    func testEarlyMorning() {
        open("due", minute: 327)
        visible(app.buttons["Edit schedule"])
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
    }
    func testRedirectFocus() {
        open("redirect", minute: 360)
        visible(app.buttons["Take a selfie"])
        visible(app.buttons["Edit Brush your teeth"])
        XCTAssertFalse(app.buttons["Mark complete"].exists)
    }
    func testSideways() {
        open("due")
        XCUIDevice.shared.orientation = .landscapeRight
        defer { XCUIDevice.shared.orientation = .portrait }
        visible(app.buttons["Take a selfie"])
        XCTAssertTrue(app.buttons["Take a selfie"].isHittable)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "landscape"
        image.lifetime = .keepAlways
        add(image)
    }
    #if targetEnvironment(simulator)
    func testPlayDay() {
        open("due", minute: 360)
        let sky = app.descendants(matching: .any)["Preview daylight, Dawn"].firstMatch
        visible(sky)
        sky.tap()
        tap("Coast")
        expectPhase("Dawn")
        tap("Play day preview")
        visible(app.buttons["Pause day preview"])
        expectPhase("Midday", timeout: 8)
        expectPhase("Night", timeout: 11)
        XCTAssertTrue(app.buttons["Play day preview"].waitForExistence(timeout: 15))
        expectPhase("Dawn")
        tap("Cancel")
        visible(app.buttons["Take a selfie"])
    }

    func testStatsMeasures() {
        open("history")
        tap("tab.Stats")
        for mode in ["Check-in delay", "Timer use", "App redirects", "Completion"] {
            tap("chartMetric")
            tap(mode)
            let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chartColumn.'")).firstMatch
            visible(day)
            day.tap()
            visible(app.buttons["openChartDay"])
            if mode == "Completion" {
                tap("openChartDay")
                visible(app.buttons["Previous month"])
            }
        }
    }

    func testSixAMWhileOpen() {
        open("overnight", minute: 359)
        visible(app.buttons["Add note"])
        XCTAssertFalse(app.buttons["Take a selfie"].exists)
        XCTAssertTrue(app.buttons["Take a selfie"].waitForExistence(timeout: 19))
        XCTAssertFalse(app.buttons["Add note"].exists)
        visible(app.buttons["Brushing guide, 2 min"])
    }

    func testLockScreenTimer() async throws {
        open("live")
        tap("Brushing guide, 2 min")
        tap("Show timer on Lock Screen")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let prompt = springboard.alerts.firstMatch
        if prompt.exists && prompt.label.contains("Off Pillow") && prompt.buttons["Allow"].firstMatch.exists {
            prompt.buttons["Allow"].firstMatch.tap()
        }
        visible(app.buttons["Turn off Lock Screen timers"])
        func snapshot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        snapshot("live-guide")
        tap("Close timer")
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 4)
        // Give SpringBoard time to create its remote widget view on a cold boot.
        try await Task.sleep(for: .seconds(5))
        snapshot("live-island")
        if ProcessInfo.processInfo.environment["BRUSH_CAPTURE_LOCK"] == "1" {
            let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.003))
            top.press(
                forDuration: 0.04,
                thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.81)))
            try await Task.sleep(for: .seconds(2))
            snapshot("live-notification-center")
            XCUIDevice.shared.press(.home)
            try await Task.sleep(for: .seconds(2))
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.69, dy: 0.037)).tap()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        } else {
            app.activate()
            // The previous accessibility hierarchy can be returned while
            // SpringBoard is still expanding the app from its Home Screen icon.
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
            visible(app.buttons["Edit Brush your teeth"])
            tap("Brushing guide, 2 min")
        }
        tap("Pause")
        visible(app.buttons["Resume"])
        snapshot("live-paused")
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 4)
        try await Task.sleep(for: .seconds(4))
        snapshot("live-island-paused")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        tap("Resume")
        tap("Reset")
        tap("Reset timer")
        visible(app.buttons["Start"])
        tap("Turn off Lock Screen timers")
        visible(app.buttons["Show timer on Lock Screen"])
        tap("Close timer")
        visible(app.buttons["Take a selfie"])
    }
    func testCoastAndPinnedTime() {
        open("due", minute: 390)
        tap("Settings")
        tap("Customize daylight")
        tap("Coast")
        let scrubber = app.descendants(matching: .any)["Preview time"].firstMatch
        visible(scrubber)
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.50)).tap()
        expectPhase("Midday")
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(
                forDuration: 0.15, thenDragTo: scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            )
        expectPhase("Night")
        tap("Now")
        expectPhase("Dawn")
        tap("Night")
        let follow = app.switches["Follow local time"].firstMatch
        visible(follow)
        follow.tap()
        tap("Save daylight")
        tap("Done")
        visible(app.staticTexts["Time to get up"])
        visible(app.buttons["Take a selfie"])
        app.terminate()
        app.launch()
        tap("Settings")
        tap("Customize daylight")
        XCTAssertTrue(app.buttons["Coast"].firstMatch.isSelected)
        expectPhase("Night")
    }
    #endif
}
