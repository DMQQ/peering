# Peering shoot script

One shoot, three outputs: a reel and TikTok cut (9:16, 30s), an App Store event video (16:9, up to 30s,
screen recordings only), and a six slide carousel (1080x1350).

Three sources run in the same take:

| Source | Why |
|---|---|
| Real-life camera (mom's S26, rear main camera, Pro Video mode, 4K 30fps, vertical) | Hands, the walk outside, the Mac and phone together |
| iPhone screen recording | Clean app footage, no glare or flicker; cut to it or composite it over the real-life shot |
| Mac screen recording (Cmd+Shift+5) | Cause and effect: touch the phone, the Mac cursor moves |

Sync mark: at the start of every take, tap the phone once in view of the camera and say "mark".
Voiceover is recorded last, to the locked cut, in a quiet room with a voice memo held close.

App Store previews and event media should be device captures only. Check the current event media
specs (length, size, screen capture rule) in App Store Connect before cutting that one.

## Prep, once

- Focus mode on, iPhone brightness at max, both devices at 100%, Mac kept awake.
- Rename the Mac to something generic (for example "MacBook"). Never show the real Mac name, pairing
  codes you use for real, account details or notifications.
- Clean Mac desktop with a neutral wallpaper. Open a Notes page, a Safari tab with a plain page, and
  a small demo repo for the agent.
- Mac paired and listed under Trusted Macs. Claude Code installed and set up on the demo repo.
- Camera: wipe the lens, lock focus and exposure, shutter near 1/60 so the Mac screen does not flicker.
- Pause 0.5 to 1s before and after every action. Move slowly. Do each take 3 times and keep the cleanest.

## The 30s cut

| Time | Voiceover | On screen | Footage |
|---|---|---|---|
| 0 to 3s | "My Mac is at home. I'm not." | "Mac: at home" | Real life: walking outside, phone comes out |
| 3 to 8s | "I open Peering and there's my screen. Live." | "Live, from anywhere" | iPhone recording: tap the Mac, picture appears |
| 8 to 14s | "Tap, scroll, type. It all happens on the Mac." | none | Thumb on the phone, cut to the Mac cursor moving |
| 14 to 23s | "When my coding agent needs permission, it asks me on the Lock Screen. One tap." | "Claude Code, Codex, OpenCode" | Lock Screen approval, then the watch close-up |
| 23 to 28s | "No account. Encrypted between my devices." | "No account. End to end encrypted." | Path indicator over cellular |
| 28 to 30s | "Peering. On the App Store." | App icon and name | Phone and Mac together on the desk |

The event cut reuses beats 2 to 5 from the screen recordings, in 16:9.

## Phone script, take by take

Record each take as its own screen recording (Control Center, record button, 3 second countdown).
The in-session labels below are generic; adjust them to what the buttons say.

### Take 1: Connect (about 20s)

1. Start on the Connect tab.
2. Start recording. Tap an empty area once (sync mark), wait 1.5s.
3. Tap the Mac under Trusted Macs.
4. Wait for the live picture. Hold 3s without touching anything.
5. Stop.

### Take 2: Control (about 35s)

1. Start in the live session. Tap the mark, wait 1s.
2. Drag the pointer slowly across the Mac screen. Pause 1s.
3. Tap to click the Notes window. Pause 1s.
4. Scroll the Safari page down and up. Pause 1s.
5. Open the keyboard and type "Hello from my phone". Pause 2s.
6. Open the picker and switch to another app or window, then a display. Pause 2s on each.
7. Stop.

### Take 3: Coding agent (about 45s, the key take)

1. Start in the session list. Tap the mark.
2. Open the Mac terminals sheet and tap Start on Claude Code (or open an existing agent chat).
3. Type a prompt that gives a visible result, for example "Add a dark mode toggle to the settings
   page". Send it.
4. Wait 2s so the first response shows.
5. Lock the phone with the side button while the agent works. Leave it locked until the permission
   prompt appears.
6. Approve it from the Lock Screen. Unlock, open the changes review, scroll the diff slowly.
7. Commit and push. Hold on the result for 2s.
8. Stop.

### Take 4: From anywhere (about 25s)

1. Turn Wi-Fi off in Control Center and check that cellular is on.
2. Start recording. Tap the mark.
3. Open Connect and tap Pair with a Mac elsewhere, or tap the Trusted Mac if it shows as reachable.
4. When the picture appears, show the connection path indicator for 3s.
5. Stop.

### Take 5: Tour (about 30s)

1. Files: open the Mac's home folder, open one preview, pause 2s.
2. Terminal: open a shell and run a short command such as `ls`, pause 2s.
3. Virtual display: switch to the phone's own screen, pause 2s.
4. Stop.

### Take 6: Home Screen (about 10s)

1. Go to the Home Screen with the Peering widgets visible. Hold 3s.
2. Swipe to the Lock Screen. Hold 3s.
3. Stop.

## Real-life shots (S26)

- Beat 1 and the walk for beat 6, outdoors.
- Hands only, no face: tapping, typing and swiping, each held 3 to 5s.
- A static phone on a stand with the screen recording running, for easy screen replacement later.
- Cutaways: the Lock Screen notification, the watch approval, phone and Mac together on the desk.
- One full uncut take of beats 1 to 4 as a fallback.

## Stills for the carousel

Screenshot (side button plus volume up) at each of these, free of anything private:

- Connect tab
- A live session showing the Mac
- Keyboard open
- Agent chat after the prompt is sent
- Lock Screen permission prompt
- Changes review
- Connection path indicator over cellular
- Files and Terminal

Carousel, every slide shows the real app large:

1. Hook: the phone showing the Mac screen, "Your Mac, anywhere".
2. Control: trackpad, keyboard, and the app, window and display picker.
3. Agent: the Lock Screen permission prompt, with the watch beside it.
4. Anywhere: the connection path indicator, "Direct, or relay when needed".
5. More: Files, Terminal and the virtual display as three crops.
6. Close: the Home Screen with widgets, the icon and "On the App Store".

The existing `marketing/social/source/remote.html` pipeline renders these at 1080x1350.

## To check before or during the shoot

- Does iOS screen recording keep capturing while the phone is locked? If not, the real-life camera
  must capture the Lock Screen part of take 3.
- The in-session control labels (picker, keyboard, trackpad) are guesses.
- Where the connection path indicator appears in a session.
- Whether "Pair with a Mac elsewhere" is a pairing flow only; an already trusted Mac may reconnect
  over cellular by tapping it directly.
- The voiceover claims "no account" and "encrypted between my devices" come from the README.
- The S26 is assumed to be the camera only, since the Android app is not on Google Play yet.
