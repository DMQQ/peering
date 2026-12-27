"""Captures the screens the second set of store art uses from the simulator into raw/v2/<lang>/.

    CAPTURE_SIM=<udid> python3 capture_v2.py en [testStoreSession testStoreLandscape testStoreZoom testStoreAgents]

No Mac host and no pairing: the app runs against its DEBUG pretend Mac, and the stills in demo/ stand in
for the streamed screen, so nothing from a real desktop can reach a capture. English only so far: the
scenes are found by their English labels.
"""
import json, os, re, shutil, subprocess, sys, tempfile
from PIL import Image

import capture

TESTS = ["testStoreSession", "testStoreLandscape", "testStoreZoom", "testStoreAgents"]


def run(lang, tests):
    tmp = tempfile.mkdtemp()
    cmd = ["xcodebuild", "test", "-project", f"{capture.ROOT}/Peering.xcodeproj", "-scheme", "Peering",
           "-destination", f"platform=iOS Simulator,id={capture.SIM}", "-resultBundlePath", f"{tmp}/r.xcresult",
           "-derivedDataPath", os.environ.get("CAPTURE_DERIVED", f"{tempfile.gettempdir()}/PeeringUI")]
    cmd += [f"-only-testing:PeeringUITests/ListingShotTests/{t}" for t in tests]
    log = subprocess.run(cmd, capture_output=True, text=True, env=dict(os.environ, TEST_RUNNER_PEERING_STORE_CAPTURE="1"))
    for line in (log.stdout + log.stderr).splitlines():
        if "error:" in line:
            print(line[:300])
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", f"{tmp}/r.xcresult", "--output-path", f"{tmp}/att"], capture_output=True)
    dest = f"{capture.HERE}/raw/v2/{lang}"
    os.makedirs(dest, exist_ok=True)
    for test in json.load(open(f"{tmp}/att/manifest.json")):
        for a in test["attachments"]:
            m = re.match(r"v2-([a-z-]+)_0_", a.get("suggestedHumanReadableName", ""))
            if m:
                Image.open(f"{tmp}/att/{a['exportedFileName']}").convert("RGB").save(f"{dest}/{m.group(1)}.png")
                print(m.group(1))
    # The result bundle holds screen recordings and every screenshot.
    shutil.rmtree(tmp)


if __name__ == "__main__":
    run(sys.argv[1], sys.argv[2:] or TESTS)
