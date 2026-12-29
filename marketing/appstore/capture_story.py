"""Captures the screens of the story set from a simulator into raw/story/<language>/.

    python3 demo/story/desktops.py
    CAPTURE_SIM=<udid of an iPhone Pro Max> python3 capture_story.py en de ja      # or en:testHero,testTrackpad
    CAPTURE_TAG=pad- CAPTURE_SIM=<udid of a 13 inch iPad> python3 capture_story.py en:testHero,testKeyboard,testShortcuts,testFiles

No Mac host and no pairing: the app runs against its DEBUG pretend Mac, whose screen is a still from demo/story.
The simulator restarts in each language, so its keyboard and Lock Screen are that language's own.
"""
import json, os, re, shutil, subprocess, sys, tempfile, time
from PIL import Image

import capture

SUITE = "PeeringUITests/StoreStoryShotTests"
SCREENS = {"testHero": "hero", "testTrackpad": "trackpad", "testKeyboard": "keyboard", "testShortcuts": "shortcuts", "testLandscape": "landscape", "testFiles": "files", "testAgent": "chat"}
KEYBOARDS = {"en": "en_US@sw=QWERTY", "de": "de_DE@sw=QWERTZ-German", "es": "es_ES@sw=QWERTY-Spanish", "fr": "fr_FR@sw=AZERTY-French", "it": "it_IT@sw=QWERTY", "pt-BR": "pt_BR@sw=QWERTY",
             "ru": "ru_RU@sw=Russian", "ja": "ja_JP-Kana@sw=Kana", "ko": "ko_KR@sw=Korean", "zh-Hans": "zh_Hans-Pinyin@sw=Pinyin10-Simplified"}
# "pad-" keeps an iPad's screens beside the iPhone's, in raw/story/pad-<language>.
TAG = os.environ.get("CAPTURE_TAG", "")
DERIVED = os.environ.get("CAPTURE_DERIVED", f"{tempfile.gettempdir()}/PeeringUI")
PREFERENCES = os.path.expanduser(f"~/Library/Developer/CoreSimulator/Devices/{capture.SIM}/data/Library/Preferences/.GlobalPreferences.plist")


def simctl(*words):
    subprocess.run(["xcrun", "simctl", *words], capture_output=True)


def speak(language):
    simctl("shutdown", capture.SIM)
    values = {"AppleLanguages": ("-json", json.dumps([language])), "AppleLocale": ("-string", capture.LOCALES[language]), "AppleKeyboards": ("-json", json.dumps([KEYBOARDS[language] + ";hw=Automatic", "emoji@sw=Emoji"]))}
    # Korea's 12 hour Lock Screen ignores the fixed time.
    values["AppleICUForce24HourTime"] = ("-bool", "YES")
    for key, value in values.items():
        subprocess.run(["plutil", "-replace", key, *value, PREFERENCES], check=True)
    simctl("boot", capture.SIM)
    simctl("bootstatus", capture.SIM, "-b")
    # Left to itself an iPad shows only the strip above its keyboard.
    simctl("spawn", capture.SIM, "defaults", "write", "com.apple.keyboard.preferences", "AutomaticMinimizationEnabled", "-bool", "NO")
    simctl("status_bar", capture.SIM, "override", "--time", os.environ.get("CAPTURE_TIME", "2026-07-15T09:41:00+02:00"), "--operatorName", " ", "--batteryState", "discharging", "--batteryLevel", "100", "--wifiBars", "3", "--cellularBars", "4")
    time.sleep(8)


def xcodebuild(action, *words, **variables):
    return subprocess.run(["xcodebuild", action, "-project", f"{capture.ROOT}/Peering.xcodeproj", "-scheme", "Peering", "-destination", f"platform=iOS Simulator,id={capture.SIM}",
                           "-derivedDataPath", DERIVED, *words], capture_output=True, text=True, env=dict(os.environ, **variables))


def alerted(lock):
    """Whether the waiting chat has reached the Lock Screen: its blue button is there. It can come seconds after the picture is taken."""
    low = lock.crop((0, lock.height // 2, lock.width, lock.height)).resize((lock.width // 6, lock.height // 12))
    return sum(r < 60 and g < 150 and b > 200 for r, g, b in low.getdata()) > 60


def attempt(language, tests):
    """The names of the screens this run took."""
    tmp, taken = tempfile.mkdtemp(), set()
    log = xcodebuild("test-without-building", "-resultBundlePath", f"{tmp}/r.xcresult", *[f"-only-testing:{SUITE}/{test}" for test in tests],
                     TEST_RUNNER_PEERING_STORE_CAPTURE="1", TEST_RUNNER_PEERING_STORE_LANGUAGE=language, TEST_RUNNER_PEERING_STORE_LOCALE=capture.LOCALES[language])
    for line in (log.stdout + log.stderr).splitlines():
        if "error:" in line:
            print(language, line[-240:], flush=True)
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", f"{tmp}/r.xcresult", "--output-path", f"{tmp}/att"], capture_output=True)
    target = f"{capture.HERE}/raw/story/{TAG}{language}"
    os.makedirs(target, exist_ok=True)
    for test in json.load(open(f"{tmp}/att/manifest.json")):
        for shot in test["attachments"]:
            name = re.match(r"story-([a-z]+)_0_", shot.get("suggestedHumanReadableName", ""))
            if name:
                picture = Image.open(f"{tmp}/att/{shot['exportedFileName']}").convert("RGB")
                # An iPad is photographed on its side.
                (picture.rotate(90, expand=True) if TAG == "pad-" else picture).save(f"{target}/{name.group(1)}.png")
                if name.group(1) != "lock" or alerted(picture):
                    taken.add(name.group(1))
    # The result bundle holds screen recordings and every screenshot.
    shutil.rmtree(tmp)
    return taken


def run(language, tests):
    speak(language)
    for _ in range(3):
        taken = attempt(language, tests)
        tests = [test for test in tests if SCREENS[test] not in taken or (test == "testAgent" and "lock" not in taken)]
        if not tests:
            print(language, "ok", flush=True)
            return True
    print(language, "NOT RETAKEN, raw/story still holds the old ones:", tests, flush=True)
    return False


if __name__ == "__main__":
    if sys.argv[1] == "build":
        built = xcodebuild("build-for-testing")
        print("\n".join(line for line in built.stdout.splitlines() if "error:" in line) or "built")
        sys.exit(built.returncode)
    jobs = [word.partition(":") for word in sys.argv[1:]]
    if not all([run(language, tests.split(",") if tests else list(SCREENS)) for language, _, tests in jobs]):
        sys.exit(1)
