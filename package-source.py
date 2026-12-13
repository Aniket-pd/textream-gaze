"""Build the Mac-only release source ZIP locally, without Git metadata or private Xcode state."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import os
os.chdir(Path(__file__).resolve().parent)
out = Path(os.environ.get("RELEASE_OUT", "Textream/build/gaze"))
out.mkdir(parents=True, exist_ok=True)
files = [Path(p) for p in (
    "README.md", "RELEASING.md", "release.py", "tools/VerifyUpdate.swift", "LICENSE", "PRIVACY.txt", "SECURITY.md", "package-source.py",
    "Textream/Vendor/Sparkle/Package.swift", "Textream/build.sh", "Textream/Info.plist", "Textream/Textream.xcodeproj/project.pbxproj",
    "Textream/Textream.xcodeproj/project.xcworkspace/contents.xcworkspacedata")]
for folder in ["Textream/Textream", "Textream/Vendor/TranscribeCpp"]:
    for path in sorted(Path(folder).rglob("*")):
        if any(p.startswith(".") for p in path.parts) or not path.is_file():
            continue
        if path.is_symlink() or (path.suffix.lower() not in {
            ".swift",".svg",".json",".png",".ttf",".xcprivacy",".entitlements",".txt"
        } and path.name not in {"LICENSE","LICENSE.transcribe.cpp"}):
            raise ValueError(f"Review unexpected source file {path}")
        files.append(path)
with ZipFile(out / "Textream-Gaze-source.zip", "w", ZIP_DEFLATED) as z:
    for p in files:
        z.write(p, "Textream-Gaze/" + str(p))
print(len(files), "files in", z.filename)
