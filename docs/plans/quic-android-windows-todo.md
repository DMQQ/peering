# Todo: QUIC on Windows and Android

Written 2026-11-23, after stages 0 to 8 of `quic-android-windows.md`. Nothing here is committed yet.

## First

* [ ] Review and commit the work (nothing has been committed). Split by area: wire catch-up, `peering-quic`, Windows host, Android native layer, Android session.
* [ ] Check whether `FingerAndCursorTest > a touch drag follows zoom and pan` also fails on `main`. It fails in the working tree, and nothing in `feature/remote` was touched by this work.

## Needs a real machine

* [ ] Build the Windows host binary on a Windows PC. BoringSSL needs CMake and NASM there (documented in `windows/README.md`, never tried).
* [ ] Run the Windows host against a real iPhone on the LAN: handshake, pairing, picture, sound, input, goodbye.
* [ ] Run the Android client against a real Mac host and against the Windows host.
* [ ] Run both through the real relay (tests only used a fake relay that follows `docs/quic-transport.md`, not the relay's own code). Use `relay/tests` as the harness.
* [ ] Check the Windows firewall rule (UDP, revision `profile-any-2`) is created on first run and the port answers from another machine.
* [ ] Check the Android Keystore signing path on a device (a non-exportable key signs the handshake through the JNI callback).
* [ ] Check a network change on a phone (Wi-Fi to cellular) keeps the connection. An iPhone is limited to 3 moves per connection because it offers 4 connection ids.
* [ ] Run the instrumented tests for the Android socket on an emulator (plan stage 7 mentions them, not written).

## After the device runs: stage 6 cleanup

* [ ] Windows: delete the TLS listener, the lane crypto and the control pipe. Update `docs/protocol.md` and `windows/README.md`.
* [ ] Android: delete the TLS fallback, the video lane and relay lane code.
* [ ] Re-run both full suites after each deletion.

## Not ported, optional

* [ ] Direct pointer input (`directCommand` datagrams) on the Windows host. It does not advertise `supportsDirectInput`, so the phone sends pointer input on the control stream. Costs some latency under loss.
* [ ] `Pacer` on Windows. Packets go out as quiche hands them over, ignoring its send times. Port `QuicPacer.swift` if bursts show up on a real link.
* [ ] armeabi-v7a build of the Android native library (only arm64-v8a and x86_64 are built).
* [ ] Stage 9 telemetry (time per path, migration counts). Neither Android nor Windows has analytics today, so this waits on that.

## Keep an eye on

* [ ] iOS is still moving on branch `quic`. Before each stage above, diff against the Swift files (`QuicSession`, `QuicListener`, `QuicRateGovernor`, `ParityPolicy`) for wire changes. The parity chunk and the v21 commands had already drifted once.
* [ ] `lintVitalAnalyzeRelease` crashes inside an AndroidX lint detector (unrelated). Release builds were verified with `-x lintVitalAnalyzeRelease`.
