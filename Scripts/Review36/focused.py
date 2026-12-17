"""Native controls and import checks for build 36. Disposable simulators only."""
from pathlib import Path
import json
import os
import plistlib
import subprocess
import sys
import review_native as qa
from review_gates import require, ROOT, UI, SEED, revision

OLD = '4ec5ca71ae8951b5d1460ae0e9154684359ae468'
NEW = 'afba352db6e3b73790c9b4375f17638bd04b2f39'
BEFORE = ROOT / '.build/previous'
OUT = ROOT / '.build/continuity'
SCREENS = {'review-basic','review-scientific','review-expanded','review-history','review-clear','review-filters','review-invalid','review-pending','review-progress','review-imported'}
def change(path, old, new):
    body = path.read_text()
    require(body.count(old) == 1, 'Unexpected test source ' + path.name)
    path.write_text(body.replace(old, new))

def prepare():
    require(os.environ['GITHUB_ACTIONS'] == 'true', 'CI only')
    require(revision()==NEW, 'Unexpected target')
    samples=ROOT/'Tests/FilesSampleExporter/SampleExporter.swift'
    change(samples,'            status = "Saved four samples to Downloads"', '''            let large = downloads.appendingPathComponent("River-reading-52.bin")
            try FileManager.default.moveItem(at: downloads.appendingPathComponent("River-reading-52.txt"),to: large)
            let handle = try FileHandle(forWritingTo: large)
            try handle.truncate(atOffset: 192 * 1024 * 1024)
            try handle.close()
            status = "Saved four samples to Downloads"''')
    with (ROOT/'Tests/Calc84UITests/FilesImportJourney.swift').open('a') as stream:
        stream.write("""
extension Calc84UITests {
    func testReviewControlsAndRealImports() throws {
        saveSamples()
        app.launch()
        XCTAssertTrue(app.buttons["Equals"].waitForExistence(timeout: 15))
        tap("9"); tap("Multiply"); tap("4"); tap("Equals")
        capture("review-basic")
        tap("Calculator mode"); tap("Scientific Calculator")
        XCTAssertTrue(app.buttons["sin"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["sin"].isHittable)
        capture("review-scientific")
        tap("Calculator mode"); tap("Basic Calculator")
        tap("7"); tap("Add"); tap("6"); tap("Equals"); tap("History")
        let result = app.buttons.matching(NSPredicate(format:"label BEGINSWITH %@", "7+6")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        let bar = app.navigationBars["History"].firstMatch
        let lower = bar.frame.minY
        XCTAssertGreaterThan(lower, app.frame.height * 0.32)
        let copy = app.buttons["history.copy"].firstMatch
        let equation = app.buttons["history.equation"].firstMatch
        XCTAssertTrue(copy.isHittable && equation.isHittable)
        XCTAssertEqual(equation.value as? String, "7+6 = 13")
        XCTAssertEqual(copy.value as? String, "13")
        for control in [result, copy, equation] {
            XCTAssertGreaterThanOrEqual(control.frame.height, 43.9)
            XCTAssertGreaterThanOrEqual(control.frame.width, 43.9)
        }
        capture("review-history")
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -lower * 0.8)))
        let timeout = Date().addingTimeInterval(6)
        while Date() < timeout && bar.frame.minY > lower * 0.55 { Thread.sleep(forTimeInterval: 0.15) }
        XCTAssertLessThan(bar.frame.minY, lower * 0.55)
        XCTAssertTrue(copy.isHittable && equation.isHittable)
        for control in [result, copy, equation] {
            XCTAssertGreaterThanOrEqual(control.frame.height, 43.9)
            XCTAssertGreaterThanOrEqual(control.frame.width, 43.9)
        }
        capture("review-expanded")
        equation.tap()
        copy.tap()
        tap("Clear")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["Clear History"].waitForExistence(timeout: 5))
        capture("review-clear")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        tap("Done")
        app.terminate()
        openDisposableLibrary()
        for title in ["Videos", "Favs", "Photos"] {
            let chip = app.buttons[title].firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 10))
            XCTAssertTrue(chip.isHittable)
            XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
            XCTAssertGreaterThanOrEqual(chip.frame.width, 44)
            chip.tap()
            XCTAssertTrue(app.buttons["Show All Snaps"].waitForExistence(timeout: 5))
            XCTAssertTrue(chip.isSelected)
            if title == "Photos" { capture("review-filters") }
            chip.tap()
            XCTAssertTrue(app.buttons["Add Photos or Files"].waitForExistence(timeout: 10))
            XCTAssertFalse(chip.isSelected)
        }
        tap("Add to Library"); tap("From a Backup"); tap("Import")
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 15))
        cancel.tap()
        XCTAssertTrue(app.staticTexts["No file selected."].waitForExistence(timeout: 10))
        tap("Import")
        let error = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "Couldn’t prepare this backup")).firstMatch
        selectSample("Invalid-sample.calc84backup", until: error)
        XCTAssertFalse(app.buttons["Review Backup"].isEnabled)
        capture("review-invalid")
        tap("Close")
        tap("Add to Library"); tap("Import from Files"); tap("Import")
        selectSample("River-reading-52.bin", until: app.staticTexts["River-reading-52.bin"])
        let apply = app.buttons["files.apply"]
        XCTAssertTrue(apply.isEnabled)
        capture("review-pending")
        apply.tap()
        if app.buttons["Cancel Import"].waitForExistence(timeout: 8) {
            capture("review-progress")
        }
        XCTAssertTrue(app.staticTexts["1 file imported"].waitForExistence(timeout: 100))
        capture("review-imported")
        tap("Close")
        XCTAssertTrue(app.buttons["1 Snap"].waitForExistence(timeout: 20))
    }
}
""")
    for dir in (ROOT,):
        subprocess.run([sys.executable,'Scripts/prepare_simulator.py','--build-only'] if dir==BEFORE else
                       [sys.executable,'Scripts/prepare_simulator.py'],check=True,cwd=dir)
        subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json'],cwd=dir,check=True)

def run():
    prepare()
    OUT.mkdir(exist_ok=True)
    review=qa.Review('direct')
    try:
        qa.boot(review.device)
        review.xcode('build')
        qa.simctl('shutdown',review.device)
        with review.fresh():
            qa.simctl('launch',review.device,'com.apple.DocumentsApp')
            qa.simctl('install',review.device,review.product_path('FilesSampleExporter'))
            try:
                result=review.xcode('controls',{UI+'/'+UI+'/testReviewControlsAndRealImports'})
            except SystemExit:
                report=(qa.SIM/'controls.log').read_text(errors='replace')
                for label in ['Invalid-sample.calc84backup','River-reading-52.bin']:
                    for marker in ['Files still open for ','Expected Calc84 to handle fixture ']:
                        if marker+label in report:print('Controlled picker diagnostic',marker,label,flush=True)
                raise
            raw=qa.SIM/'extra-raw'
            subprocess.run(['xcrun','xcresulttool','export','attachments','--path',result,'--output-path',raw],
                           stdout=subprocess.DEVNULL,check=True)
            qa.SCREEN_NAMES=SCREENS
            names=qa.export_screens(raw,OUT)
            require(SCREENS-{'review-progress'} <= set(names),'A required capture was missing')
        (OUT/'checks.json').write_text(json.dumps(dict(after=NEW,sampleMiB=192,
            runs=review.report['runs'],captures=names),indent=2))
    finally:
        qa.simctl('shutdown',review.device,check=False)
        qa.simctl('delete',review.device,check=False)

if __name__=='__main__':
    run()
