"""Native controls and import checks for build 34. Disposable simulators only."""
from pathlib import Path
import json
import os
import re
import subprocess
import sys
import review_native as qa
from review_gates import require, ROOT, UI, revision

NEW = 'e5a613eac13d1239cd294126434206380f6ac184'
OUT = ROOT / '.build/continuity'
def change(path, old, new):
    body = path.read_text()
    require(body.count(old) == 1, 'Unexpected test source ' + path.name)
    path.write_text(body.replace(old, new))

def prepare():
    require(os.environ['GITHUB_ACTIONS'] == 'true', 'CI only')
    require(revision()==NEW, 'Unexpected target')
    samples=ROOT/'Tests/FilesSampleExporter/SampleExporter.swift'
    change(samples,'            status = "Saved four samples to Downloads"', '''            let large = downloads.appendingPathComponent("River-reading-52.txt")
            let handle = try FileHandle(forWritingTo: large)
            try handle.truncate(atOffset: 192 * 1024 * 1024)
            try handle.close()
            status = "Saved four samples to Downloads"''')
    picker=ROOT/'Tests/Calc84UITests/FilesImportJourney.swift'
    change(picker,'let deadline = Date().addingTimeInterval(35)','let deadline = Date().addingTimeInterval(100)')
    change(picker,'XCTAssertTrue(destination.waitForExistence(timeout: 20)','XCTAssertTrue(destination.waitForExistence(timeout: 85)')
    change(picker,'let open = picker.buttons["Open"]','''let open = app.buttons.matching(NSPredicate(format:"label == %@ OR label BEGINSWITH %@", "Open", "Open (")).firstMatch''')
    change(picker,'        let thumb = cell.images.firstMatch','''        if name == "River-reading-52.txt" {
            if !cell.isHittable { app.swipeUp() }
            XCTAssertTrue(cell.isHittable)
            cell.tap()
            Thread.sleep(forTimeInterval: 1.5)
            if filesNavigation(app).exists && cell.exists { capture("review-picker") }
        } else {
        let thumb = cell.images.firstMatch''')
    change(picker,'        // Single-file pickers','        }\n        // Single-file pickers')
    change(picker,'        var confirmations = 0','''        var confirmations = 0
        var attempts = 0''')
    change(picker,'            // Retry a missed tap',r'''            if name == "River-reading-52.txt" && attempts < 3 {
                print("QAFile open=\(open.exists && open.isEnabled && open.isHittable) selected=\(cell.exists && cell.isSelected) alert=\(app.alerts.firstMatch.exists) attempts=\(attempts) confirmations=\(confirmations)")
                if confirmations == 0 && !(open.exists && open.isEnabled) && cell.exists && cell.isHittable && !cell.isSelected && !app.alerts.firstMatch.exists {
                    if attempts == 1 {
                        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5,dy: 0.27)).tap()
                    } else if attempts == 2 && cell.images.firstMatch.exists && cell.images.firstMatch.isHittable {
                        cell.images.firstMatch.tap()
                    }
                }
                attempts += 1
            }
            // Retry a missed tap''')
    change(picker,'        // The filename alone','''        if name == "River-reading-52.txt" && picker.exists {
            capture("review-picker-still-open")
        }
        // The filename alone''')
    with (ROOT/'Tests/Calc84UITests/FilesImportJourney.swift').open('a') as stream:
        stream.write("""
extension Calc84UITests {
    func testReviewControlsAndRealImports() throws {
        saveSamples()
        app.launch()
        XCTAssertTrue(app.buttons["Equals"].waitForExistence(timeout: 15))
        tap("7"); tap("Add"); tap("6"); tap("Equals"); tap("History")
        let result = app.buttons.matching(NSPredicate(format:"label BEGINSWITH %@", "7+6")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))

        tap("Clear")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["Clear History"].waitForExistence(timeout: 5))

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

        tap("Close")
        tap("Add to Library"); tap("Import from Files"); tap("Import")
        selectSample("River-reading-52.txt", until: app.staticTexts["River-reading-52.txt"])
        let apply = app.buttons["files.apply"]
        XCTAssertTrue(apply.isEnabled)

        apply.tap()
        XCTAssertTrue(app.staticTexts["1 file imported"].waitForExistence(timeout: 100))

        tap("Close")
        XCTAssertTrue(app.buttons["1 Snap"].waitForExistence(timeout: 20))
    }
}
""")
    subprocess.run([sys.executable,'Scripts/prepare_simulator.py'],check=True,cwd=ROOT)
    subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json'],cwd=ROOT,check=True)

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
                review.xcode('controls',{UI+'/'+UI+'/testReviewControlsAndRealImports'})
            except SystemExit:
                report=(qa.SIM/'controls.log').read_text(errors='replace')
                for label in ['Invalid-sample.calc84backup','River-reading-52.txt']:
                    for marker in ['Files still open for ','Expected Calc84 to handle fixture ']:
                        if marker+label in report:print('Controlled picker diagnostic',marker,label,flush=True)
                for line in re.findall(r'QAFile open=(?:true|false) selected=(?:true|false) alert=(?:true|false) attempts=\d+ confirmations=\d+',report):
                    print(line,flush=True)
                raw=qa.SIM/'text-screens'
                subprocess.run(['xcrun','xcresulttool','export','attachments','--path',qa.SIM/'controls.xcresult','--output-path',raw],stdout=subprocess.DEVNULL,check=True)
                qa.SCREEN_NAMES={'review-picker','review-picker-still-open'}
                try:qa.export_screens(raw,OUT)
                except ValueError:pass
                raise
        (OUT/'checks.json').write_text(json.dumps(dict(after=NEW,sampleMiB=192,
            runs=review.report['runs'],sampleFormat="txt",cancelAndRetry=True,rejectedInvalidBackup=True,imported=1),indent=2))
    finally:
        qa.simctl('shutdown',review.device,check=False)
        qa.simctl('delete',review.device,check=False)

if __name__=='__main__':
    run()
