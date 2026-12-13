# Publish Textream Gaze updates

Use the release Mac and the [official repository](https://github.com/Aniket-pd/textream-gaze). This workflow uses GitHub Releases for files and GitHub Pages for the signed Sparkle feed. Code pushes by themselves do not ship software. Version 1.0 and preview users install the new DMG once. From 1.1 onward, automatic checks run about daily when the app is open. Users can disable checks or installation on quit in Settings → Updates.

## Ship a new version

Start from an up-to-date main branch with your tested changes committed. Write release notes outside the repository. The example assumes the next patch release is 1.1.1. Use an unused, higher version each time.

    git pull --ff-only origin main
    export NOTARY_PROFILE='your-notarytool-profile-name'
    ./release.py prepare 1.1.1

The command increments the Mac build number, updates the website version and README, builds and signs both architectures, submits to Apple, staples the ticket, signs the update feed, verifies the signatures against the embedded public key, and creates checksums and source. It leaves the files local. Keychain may request access for the verified Sparkle signing tool.

Check the DMG in Textream/build/release-1.1.1. Test the app from a writable Applications folder. Verify Help → Quick Start, mode changes while paused and playing, saving a document, Settings → Updates, and Textream Gaze → Check for Updates. Review all diffs before committing.

    git diff --check
    git diff
    git add -u
    git commit -m "Release Textream Gaze 1.1.1"
    ./release.py publish 1.1.1 --notes /path/to/notes.md

Publish verifies the signed feed and installer, pushes a version tag, publishes the DMG, source ZIP and checksums on GitHub, downloads them for byte comparison and finally fast-forwards main. Pages deploys docs from main. Check the [public site](https://aniket-pd.github.io/textream-gaze/) and [feed](https://aniket-pd.github.io/textream-gaze/appcast.xml) after Pages finishes. Use a previous updater-enabled install to test Check for Updates. A user who skips versions can jump to the latest compatible release. If support for an older macOS version is dropped, preserve the last compatible release in the feed before signing.

## Requirements and recovery

- Install Xcode, GitHub CLI and Python 3.9 or later. Authenticate gh for the repository. Keep a valid Developer ID Application identity and notarytool profile in Keychain. If multiple identities exist, set SIGN_ID to the correct certificate fingerprint.
- Keep the existing Sparkle private key safe in Keychain under the account matching the app bundle identifier. Maintain a secure encrypted backup separately. Never commit or share a private key, Apple password or notary credentials. The script verifies the release tools against a pinned SHA-256 digest. If upgrading Sparkle, review and update the digest, tool version, package manifest and notices together.
- After a build failure, fix it and use ./release.py resume 1.1.1 to rebuild the already bumped version. If only feed signing failed after stapling, use ./release.py finish 1.1.1. Use ./release.py verify 1.1.1 to recheck without accessing the private signing key.
- If publishing stops after tag creation, inspect the tag and GitHub release before retrying. Never overwrite a released version. If the upload is complete and matches local checksums, push the reviewed commit to main with a fast-forward. If an update is faulty, ship a correction with a higher version and build number.
- Do not edit docs/appcast.xml or published files by hand. Changes invalidate signatures. Each release signs the final stapled DMG. The update feed intentionally lists only the latest version while all releases share the same minimum OS.
