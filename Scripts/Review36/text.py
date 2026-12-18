"""Native controls and import checks for build 36. Disposable simulators only."""
from pathlib import Path
import json
import os
import re
import subprocess
import sys
import review_native as qa
from review_gates import require, ROOT, UI, revision

NEW = 'afba352db6e3b73790c9b4375f17638bd04b2f39'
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
    sample_type=os.environ['FILE_SHAPE']
    require(sample_type in ('lines','sparse'), 'Unrecognized fixture')
    if sample_type=='lines':
        change(samples,'            try handle.truncate(atOffset: 192 * 1024 * 1024)',r'''            let line = String(repeating: "Repeated measurement 52. ", count: 10).padding(toLength: 255, withPad: " ", startingAt: 0) + "\n"
            let block = Data(String(repeating: line, count: 4096).utf8)
            precondition(block.count == 1024 * 1024)
            for _ in 0..<192 { try handle.write(contentsOf: block) }
            let length = try handle.offset()
            precondition(length == 192 * 1024 * 1024)''')
    subprocess.run([sys.executable,'Scripts/prepare_simulator.py'],check=True,cwd=ROOT)
    subprocess.run(['git','diff','--exit-code','--quiet','--','Sources','Package.swift','Brand.json','Tests/Calc84UITests'],cwd=ROOT,check=True)

def run():
    prepare()
    OUT.mkdir(exist_ok=True)
    qa.OUT.mkdir(exist_ok=True,parents=True)
    review=qa.Review('journey')
    try:
        review.run()
        require(review.report['complete'] and review.report['sha']==NEW,'Incomplete UI test')
        require(review.report['runs']=={'journey':1},'Full journey not verified')
        (OUT/'checks.json').write_text(json.dumps(dict(after=NEW,sampleMiB=192,journey=True,
            runs=review.report['runs'],sampleFormat="txt",contents=os.environ["FILE_SHAPE"],cancelAndRetry=True,rejectedInvalidBackup=True,imported=1,verifiedAfterRelaunch=True),indent=2))
    except SystemExit:
        log=qa.SIM/'journey.log'
        if log.is_file():
            report=log.read_text(errors='replace')
            for label in ['Invalid-sample.calc84backup','River-reading-52.txt','Generic-sample.bin','Orchard-sample.calc84backup']:
                for marker in ['Files still open for ','Expected Calc84 to handle fixture ']:
                    if marker+label in report:print('Controlled picker diagnostic',marker,label,flush=True)
        raise
if __name__=='__main__':
    run()
