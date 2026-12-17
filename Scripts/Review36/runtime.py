"""Measure the pinned app with a synthetic calculator entry only."""
from pathlib import Path
import os,sys,subprocess,shutil,json,plistlib,re,time
import review_native as qa
from review_gates import ROOT, require, revision, UI, APP
NEW='36d408383f4b1986542b3b17f8b12140ff42af0a'
OUT=ROOT/'.build/continuity'
def installed():
    options=[]
    for r in json.loads(qa.simctl('list','runtimes','--json'))['runtimes']:
        if r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS-') and r.get('isAvailable'):
            number=tuple(int(i) for i in r['version'].split('.'))
            if number>=(17,0):options.append((number,r['identifier']))
    return sorted(options)

def runtime():
    choices=installed()
    attempts={}
    print('Available iOS runtimes:',[r[0] for r in choices],flush=True)
    for version in ('17.0','17.5'):
        if choices and choices[0][0][0]==17:break
        if shutil.disk_usage(ROOT).free < 22*1024**3:
            attempts[version]='Under 22 GiB free for runtime install'
            break
        try:
            result=subprocess.run(['xcodebuild','-downloadPlatform','iOS','-buildVersion',version],
                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=900)
            status='Exit '+str(result.returncode)
            if 'not available' in result.stdout.lower():status+=' unavailable'
            if 'not found' in result.stdout.lower():status+=' not found'
            attempts[version]=status
        except subprocess.TimeoutExpired:
            attempts[version]='Timed out'
        print('Apple runtime request',version,attempts[version],flush=True)
        time.sleep(5)
        choices=installed()
    require(choices,'No compatible runtime')
    number,value=choices[0]
    device='iPhone-15' if number[0]<26 else 'iPhone-17-Pro'
    print('Selected',value,device,flush=True)
    return value,device,attempts

UI_TEST=r'''
import XCTest
extension Calc84UITests {
    func testMeasuredCalculatorLaunchAndScroll() {
        continueAfterFailure = true
        for _ in 0..<3 {
            app.terminate()
            let start = Date()
            app.launch()
            XCTAssertTrue(app.buttons["Equals"].waitForExistence(timeout: 30))
            print("QA36 launchMs=\(Int(Date().timeIntervalSince(start) * 1000))")
        }
        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        func read(_ expected: String) {
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline && (!display.exists || display.value as? String != expected) { Thread.sleep(forTimeInterval: 0.25) }
            let val = display.exists ? display.value as? String : nil
            let observations = ["0","2","2+","2+3","5","5×4","20","7","23","2+3×4"]
            let index = observations.firstIndex(of: val ?? "") ?? (display.exists ? 90 : 91)
            print("QA36 readoutIndex=\(index)")
            let byLabel = app.descendants(matching:.any).matching(NSPredicate(format:"label == %@ AND value == %@", "Calculator display", expected)).firstMatch
            print("QA36 correctByLabel=\(byLabel.exists)")
            XCTAssertTrue(val == expected || byLabel.exists)
        }
        app.buttons["Clear all"].tap()
        app.buttons["2"].tap(); app.buttons["Add"].tap(); app.buttons["3"].tap()
        app.buttons["Equals"].tap()
        capture("review-sum")
        read("5")
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        device.orientation = .landscapeLeft
        let bound = Date().addingTimeInterval(15)
        while app.frame.width <= app.frame.height && Date() < bound { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        let start = Date()
        app.swipeUp()
        app.swipeDown()
        print("QA36 scrollPairMs=\(Int(Date().timeIntervalSince(start) * 1000))")
        app.swipeUp()
        let equals = app.buttons["Equals"]
        if !equals.isHittable { app.swipeUp() }
        let wide = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        wide.name = "review-landscape"
        wide.lifetime = .keepAlways
        add(wide)
        XCTAssertTrue(equals.isHittable)
        XCTAssertGreaterThanOrEqual(equals.frame.height,43.9)
        XCTAssertGreaterThanOrEqual(equals.frame.width,43.9)
        tap("Multiply"); tap("4"); tap("Equals")
        app.swipeDown()
        device.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.2)
        capture("review-product")
        read("20")
        tap("7")
        read("7")
    }
}
'''
APP_TEST=r'''
import UIKit
import XCTest
@MainActor
final class RuntimeConditionsTests: XCTestCase {
    func testReadRuntimeConditions() {
        print("QA36 reducedTransparency=\(UIAccessibility.isReduceTransparencyEnabled)")
        print("QA36 darkerColors=\(UIAccessibility.isDarkerSystemColorsEnabled)")
        XCTAssertGreaterThanOrEqual(ProcessInfo.processInfo.operatingSystemVersion.majorVersion,17)
    }
}
'''
def sample_idle(review):
    qa.simctl('terminate',review.device,qa.BUNDLE,check=False)
    output=qa.simctl('launch',review.device,qa.BUNDLE)
    pid=str(int(output.split(':')[-1].strip()))
    def sample():
        record=subprocess.run(['ps','-p',pid,'-o','rss=,time='],capture_output=True,text=True)
        if record.returncode:return None
        rss,cpu=record.stdout.strip().split()
        return [int(rss),round(sum(float(t)*60**i for i,t in enumerate(reversed(cpu.split(':')))),3)]
    time.sleep(4)
    values=[]
    for _ in range(11):
        values.append(sample())
        time.sleep(1)
    qa.simctl('terminate',review.device,qa.BUNDLE,check=False)
    results=[v for v in values if v]
    if len(results)!=len(values):return {'sampleCount':len(results)}
    return {'sampleCount':len(results),'maxIdleRSSKiB':max(v[0] for v in results),'idleCPUSeconds':round(results[-1][1]-results[0][1],3)}

def prepare(path):
    (path/'Tests'/UI/'MeasuredCalculator.swift').write_text(UI_TEST)
    (path/'Tests'/APP/'RuntimeConditionsTests.swift').write_text(APP_TEST)
    subprocess.run([sys.executable,'Scripts/prepare_simulator.py','--build-only'],cwd=path,check=True)
    subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json'],cwd=path,check=True)
def run():
    require(os.environ['GITHUB_ACTIONS']=='true' and revision()==NEW,'Unexpected revision')
    runtime_id,model,attempts=runtime()
    os.environ['CALC84_SIMULATOR_RUNTIME']=runtime_id
    prepare(ROOT)
    report=dict(after=NEW,runtime=runtime_id,device=model,requested=attempts,measurements={})
    device=qa.simctl('create','Calc84 Older Runtime','com.apple.CoreSimulator.SimDeviceType.'+model,runtime_id)
    try:
        (qa.SIM/'device-id.txt').write_text(device)
        review=qa.Review('older')
        qa.boot(device)
        qa.simctl('spawn',device,'defaults','write','com.apple.Accessibility','ReduceTransparencyEnabled','-bool','true')
        qa.simctl('spawn',device,'defaults','write','com.apple.Accessibility','EnhancedBackgroundContrastEnabled','-bool','true')
        qa.simctl('shutdown',device)
        qa.boot(device)
        qa.simctl('ui',device,'increase_contrast','enabled',check=False)
        failures=[]
        OUT.mkdir(exist_ok=True)
        for number,folder in [('36',ROOT)]:
            review.path=folder/'.build/simulator'
            review.xcode('build'+number)
            app=review.product_path('Calc84')
            info=plistlib.loads((app/'Info.plist').read_bytes())
            require(info['CFBundleVersion']==number,'Build mismatch')
            qa.simctl('install',device,app)
            metrics=sample_idle(review)
            methods={APP+'/RuntimeConditionsTests/testReadRuntimeConditions', UI+'/'+UI+'/testMeasuredCalculatorLaunchAndScroll'}
            if number=='36':
                methods.add(UI+'/'+UI+'/testCalculatorAcceptsOffCenterAndRapidKeypadTaps')
                methods.add(UI+'/'+UI+'/testCalculatorRepeatedEqualsChainsFromTheResultAndDigitsStartFresh')
                methods.add(UI+'/'+UI+'/testCalculatorBasicAndScientificKeySizes')
                methods.add(UI+'/'+UI+'/testCalculatorHistoryCopyButtonLeavesTheEntryAndHistoryIntact')
                methods.add(APP+'/CalculatorCopyTests/testLocalCopySeparatesEquationExpressionAndAnswer')
            try:
                review.xcode('scenario'+number,methods)
            except SystemExit:
                failures.append(number)
            result=review.path/('scenario'+number+'.xcresult')
            if result.exists():
                raw=review.path/'measured'
                subprocess.run(['xcrun','xcresulttool','export','attachments','--path',result,'--output-path',raw],stdout=subprocess.DEVNULL,check=True)
                qa.SCREEN_NAMES={'review-sum','review-landscape','review-product'}
                try:
                    metrics['screens']=qa.export_screens(raw,OUT/number)
                except ValueError:
                    print('No measured screenshots',number)
            log=(review.path/('scenario'+number+'.log')).read_text(errors='replace')
            for key in ['launchMs','scrollPairMs','reducedTransparency','darkerColors','readoutIndex','correctByLabel']:
                entries=re.findall(r'QA36 '+key+r'=(true|false|[0-9]+)\b',log)
                metrics[key]=[json.loads(v) for v in entries]
            report['measurements'][number]=metrics
            print('Build',number,metrics,flush=True)
        report['runs']=review.report['runs']
        report['failedBuilds']=failures
        (OUT/'checks.json').write_text(json.dumps(report,indent=2))
        require(not failures,'Runtime check failed')
    finally:
        qa.simctl('shutdown',device,check=False)
        qa.simctl('delete',device,check=False)
if __name__=='__main__':run()
