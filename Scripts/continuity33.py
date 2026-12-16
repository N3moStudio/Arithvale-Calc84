"""Extra native checks for users updating directly from build 32. Disposable simulators only."""
from pathlib import Path
import json
import os
import plistlib
import subprocess
import sys
import review_native as qa
from review_gates import require, ROOT, UI, SEED, revision

OLD = '4ec5ca71ae8951b5d1460ae0e9154684359ae468'
NEW = 'f6ebe18c66dbb01567a29a008c85433ac5652c33'
BEFORE = ROOT / '.build/previous'
OUT = ROOT / '.build/continuity'
SCREENS = {'review-history','review-clear','review-filters','review-invalid','review-pending','review-progress','review-imported'}
def change(path, old, new):
    body = path.read_text()
    require(body.count(old) == 1, 'Unexpected test source ' + path.name)
    path.write_text(body.replace(old, new))

def prepare():
    require(os.environ['GITHUB_ACTIONS'] == 'true', 'CI only')
    require(revision()==NEW, 'Unexpected target')
    require(subprocess.check_output(['git', 'rev-parse', 'HEAD'],cwd=BEFORE,text=True).strip()==OLD, 'Unexpected baseline')
    (BEFORE / 'Vendor').symlink_to(ROOT/'Vendor',target_is_directory=True)
    for folder in (BEFORE,ROOT):
        seed=folder/'Tests/Calc84AppTests/UpgradeContinuityTests.swift'
        if folder==BEFORE:
            change(seed,'#if CALC84_BASELINE','#if targetEnvironment(simulator)')
            change(seed,'for suffix in BackupFileProbe.extensions where suffix != "calc84backup"', 'for suffix in BackupFileProbe.extensions')
            change(seed,'try check(exports.count == 2)','try check(exports.count == 3)')
        else:
            change(seed,'prior.exports.count == 2','prior.exports.count == 3')
    samples=ROOT/'Tests/FilesSampleExporter/SampleExporter.swift'
    change(samples,'            status = "Saved four samples to Downloads"', '''            let large = downloads.appendingPathComponent("River-reading-52.txt")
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
        tap("7"); tap("Add"); tap("6"); tap("Equals"); tap("History")
        let result = app.buttons.matching(NSPredicate(format:"label BEGINSWITH %@", "7+6")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        capture("review-history")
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
        let error = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "Couldn’t prepare this backup")).firstMatch
        selectSample("Invalid-sample.calc84backup", until: error)
        XCTAssertFalse(app.buttons["Review Backup"].isEnabled)
        capture("review-invalid")
        tap("Close")
        tap("Add to Library"); tap("Import from Files"); tap("Import")
        selectSample("River-reading-52.txt", until: app.staticTexts["River-reading-52.txt"])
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
    for dir in (BEFORE,ROOT):
        subprocess.run([sys.executable,'Scripts/prepare_simulator.py','--build-only'] if dir==BEFORE else
                       [sys.executable,'Scripts/prepare_simulator.py'],check=True,cwd=dir)
        subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json'],cwd=dir,check=True)

def check(review,number):
    path=Path(qa.simctl('get_app_container',review.device,qa.BUNDLE,'app'))
    info=plistlib.loads((path/'Info.plist').read_bytes())
    require(info['CFBundleVersion']==str(number) and info['CFBundleIdentifier']==qa.BUNDLE,'Incorrect build')
    print('Verified installed build',number,flush=True)

def run():
    prepare()
    OUT.mkdir(exist_ok=True)
    review=qa.Review('direct')
    try:
        qa.boot(review.device)
        review.xcode('build')
        review.path=BEFORE/'.build/simulator'
        review.xcode('build-before')
        review.xcode('seed',{'Calc84AppTests/UpgradeContinuityTests/testWriteSeed'})
        check(review,32)
        review.check_opt_outs('before install')
        review.path=qa.SIM
        qa.simctl('install',review.device,review.product_path('Calc84'))
        check(review,33)
        review.check_opt_outs('after install')
        review.xcode('read',{SEED})
        review.check_opt_outs('after launch')
        print('Direct 32 to 33 update passed, including three archive formats and persisted opt-outs',flush=True)
        qa.simctl('shutdown',review.device)
        with review.fresh():
            qa.simctl('launch',review.device,'com.apple.DocumentsApp')
            qa.simctl('install',review.device,review.product_path('FilesSampleExporter'))
            result=review.xcode('controls',{UI+'/'+UI+'/testReviewControlsAndRealImports'})
            raw=qa.SIM/'extra-raw'
            subprocess.run(['xcrun','xcresulttool','export','attachments','--path',result,'--output-path',raw],
                           stdout=subprocess.DEVNULL,check=True)
            qa.SCREEN_NAMES=SCREENS
            names=qa.export_screens(raw,OUT)
            require(SCREENS-{'review-progress'} <= set(names),'A required capture was missing')
        (OUT/'checks.json').write_text(json.dumps(dict(before=OLD,after=NEW,optOuts=review.report['optOutChecks'],
            runs=review.report['runs'],captures=names),indent=2))
    finally:
        qa.simctl('shutdown',review.device,check=False)
        qa.simctl('delete',review.device,check=False)

if __name__=='__main__':
    run()
