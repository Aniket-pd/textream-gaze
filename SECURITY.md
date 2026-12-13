# Textream Gaze security

Starting in 1.1, Sparkle verifies signed feeds and update archives against the embedded Ed25519 public key. The Mac build also uses Developer ID signing and Apple notarization. Automatic checks and installation on quit can be disabled in Settings → Updates. Older releases require a manual upgrade. Get releases from the maintainer’s official distribution channel and compare the SHA-256 checksum. Keep macOS security protections enabled. Developer builds are for local testing only.

Browser and Director services are disabled by default. Enabling them can make scripts or playback controls available to others on your network. Use only on trusted networks and disable after use. Treat external links that launch playback, scripts and downloaded models as untrusted unless you know the source. Review PRIVACY.txt before sharing scripts or enabling sensors.

Report potential vulnerabilities privately to the maintainer, [Aniket-pd](https://github.com/Aniket-pd), through [private vulnerability reporting](https://github.com/Aniket-pd/textream-gaze/security/advisories/new). Include the app version and macOS version. Omit recordings, private scripts, credentials and personal information.
