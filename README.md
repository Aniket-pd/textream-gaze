# Textream Gaze for Mac

A free, independent edition of [Textream](https://github.com/f/textream) by Fatih Kadir Akın, originally proposed by Semih Kışlar. Aniket-pd maintains the gaze edition. There is no subscription, login or license key. [Optional tips](https://buymeacoffee.com/aniket_pd) support Aniket-pd.

[Website](https://aniket-pd.github.io/textream-gaze/) · [Preview release and checksums](https://github.com/Aniket-pd/textream-gaze/releases/tag/v1.0.0-preview.1) · [Report an issue](https://github.com/Aniket-pd/textream-gaze/issues)

**Preview status** — The Mac installer has a Developer ID signature. Apple has not notarized this preview. macOS may block it. Keep your security settings enabled. Developers can build the app from source using the instructions below.

## Start reading

Use macOS 15 or newer on Apple silicon or Intel. Open the disk image, drag Textream Gaze to Applications and eject the disk. On first launch, pick a setup and choose **Start reading**.

- **Classic** scrolls at a fixed speed without the camera or microphone.
- **Follow Gaze** uses the camera on your Mac. Look at each calibration point while keeping your head still. Use a pinned overlay if the estimate drifts.
- **Word Tracking** highlights the words you say. Apple may process audio. Select a supported local model in Settings for offline recognition.

Press Esc to stop. Replace the sample with your script, save it with ⌘ S and start with ⌘ Return. Change listening and overlay modes separately in Settings. Help → Quick Start reopens the guide. Skip preserves your settings. Saved .textream documents remain compatible. Back them up before editing. This fork uses its own app ID, preferences, model folder and textream-gaze URL scheme. Updates are manual.

## Build locally

Use Xcode 26.3 with the macOS SDK, command line tools and an internet connection for Swift Package Manager. The Textream scheme builds the Mac app. The shared Xcode project also describes upstream iOS targets outside the scope of this Mac edition. The landing page is in docs/.

    ./Textream/build.sh

The script builds both architectures and signs locally using an ad hoc signature. Open Textream/build/gaze/Textream-Gaze.dmg for local development. Do not distribute a development build. The script accepts SIGN_ID set to your own Developer ID Application certificate fingerprint for distribution preparation. Signing alone does not notarize the app. The script never publishes or submits software.

The Swift package pins the TranscribeCpp v0.2.3 binary and checksum. See Textream/Vendor/TranscribeCpp/Package.swift. Native library sources are available [upstream](https://github.com/handy-computer/transcribe.cpp/tree/v0.2.3). Model weights are separate, optional downloads under their own licenses.

## License and privacy

The app and fork contributions use the [MIT license](LICENSE). Preserve the full notice when redistributing. See [bundled components and notices](Textream/Textream/Resources/Privacy-and-Licenses.txt), [data handling](PRIVACY.txt) and [security](SECURITY.md). Third-party names and trademarks remain with their owners. No endorsement by Apple or the upstream project is implied.
