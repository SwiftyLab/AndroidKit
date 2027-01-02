# Releasing

AndroidKit has no store release of its own; this is what an app built on it needs to publish.

## Releasing

AndroidKit is a library and has no store release. HelloUIKit is a debug-signed example and isn't
published. A release build for a device is `make apk CONFIG=release`. To publish an app built on it, sign
with your own keystore (`KEYSTORE=...`, which `package-apk.sh` and `package-gradle.sh` read; the passwords are
currently the debug key's) and set `TARGET_SDK` as the store requires.

Published apps must include the third-party notices. `package-apk.sh` puts
[THIRD_PARTY_NOTICES.txt](../THIRD_PARTY_NOTICES.txt) in the APK's assets (so does `package-gradle.sh`); package it too
if you build the APK another way, and show it in the app, e.g. on an acknowledgements screen. The notices of
libraries in `DEPENDENCIES` aren't in it: they're the app's to add.
