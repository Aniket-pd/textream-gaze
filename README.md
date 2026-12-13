# Textream Gaze for Mac

A free, independent edition of [Textream](https://github.com/f/textream) by Fatih Kadir Akın, originally proposed by Semih Kışlar. Aniket-pd maintains the gaze edition. There is no subscription, login or license key. [Optional tips](https://buymeacoffee.com/aniket_pd) support Aniket-pd.

[Website](https://aniket-pd.github.io/textream-gaze/) · [Release and checksums](https://github.com/Aniket-pd/textream-gaze/releases/tag/v1.1.0) · [Report an issue](https://github.com/Aniket-pd/textream-gaze/issues)

**[Download Textream Gaze 1.1.0 for Mac](https://github.com/Aniket-pd/textream-gaze/releases/download/v1.1.0/Textream-Gaze.dmg)** · Signed with Developer ID and notarized by Apple.

## Start reading

Use macOS 15 or newer on Apple silicon or Intel. Open the disk image, drag Textream Gaze to Applications and eject the disk. On first launch, pick a setup and choose **Start reading**.

- **Classic** scrolls at a fixed speed without a microphone. Choose Pinned or Floating to read without a camera.
- **Voice Pause** uses the microphone to pause scrolling when you stop talking.
- **Follow Gaze** uses the camera on your Mac. Look at each calibration point while keeping your head still. Use a pinned overlay if the estimate drifts.
- **Word Tracking** highlights the words you say. Apple may process audio. Select a supported local model in Settings for offline recognition.

### Quick Controls in 1.1

Replace the sample with your script, save it with ⌘S and start with ⌘Return. The toolbar estimates the current page’s duration at your selected pace, excluding pauses. Word Tracking follows your voice and shows the word count alone.

- Choose **Scrolling** beside Play with ⌘1–3 for Classic, Voice Pause or Word Tracking.
- Choose **Position** with ⌥⌘1–4 for Pinned, Floating, Follow Gaze or Full Screen. The two choices work independently.
- Use the sliders button for speed, text size, opacity and elapsed time. During a take, the same button also switches modes. Look near the top of the screen for the stationary controls in Follow Gaze and cursor tracking.
- While the prompter has focus, press Space to pause or resume. ↑ and ↓ change the pace by 10 words per minute in Classic and Voice Pause. Esc closes the controls first, then stops playback.
- Open Settings with ⌘, to preview changes and configure speech, displays and remote controls.

Help → Quick Start reopens the guide. Skip preserves your settings. Saved .textream documents remain compatible. Back them up before editing. This fork uses its own app ID, preferences, model folder and textream-gaze URL scheme. Starting with 1.1, Sparkle checks GitHub for signed updates daily while the app is open and can install them when you quit. Change either preference in **Settings → Updates**, or choose **Textream Gaze → Check for Updates…**. If you have 1.0 or a preview without that menu item, quit the app and replace it in Applications once using the installer above.

Maintainers can [prepare and publish updates](RELEASING.md) from the signed release Mac.

## Build locally

Use Xcode 26.3 with the macOS SDK, command line tools and an internet connection for Swift Package Manager. The Textream scheme builds the Mac app. The shared Xcode project also describes upstream iOS targets outside the scope of this Mac edition. The landing page is in docs/.

    ./Textream/build.sh

The script builds both architectures and signs locally using an ad hoc signature. Open Textream/build/gaze/Textream-Gaze.dmg for local development. Do not distribute a development build. The script accepts SIGN_ID set to your own Developer ID Application certificate fingerprint for distribution preparation. Signing alone does not notarize the app. The script never publishes or submits software.

The updater uses [Sparkle 2.10.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1), pinned by URL and checksum. Forks should use their own feed URL, signing key and bundle identifier. The Swift package pins the TranscribeCpp v0.2.3 binary and checksum. See Textream/Vendor/TranscribeCpp/Package.swift. Native library sources are available [upstream](https://github.com/handy-computer/transcribe.cpp/tree/v0.2.3). Model weights are separate, optional downloads under their own licenses.

## License and privacy

The app and fork contributions use the [MIT license](LICENSE). Preserve the full notice when redistributing. See [bundled components and notices](Textream/Textream/Resources/Privacy-and-Licenses.txt), [data handling](PRIVACY.txt) and [security](SECURITY.md). Third-party names and trademarks remain with their owners. No endorsement by Apple or the upstream project is implied.
