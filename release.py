#!/usr/bin/env python3
"""Local Mac release pipeline. Only publish writes to the public repository."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as XML
import zipfile

os.chdir(Path(__file__).resolve().parent)
REPO = 'Aniket-pd/textream-gaze'
SITE = 'https://aniket-pd.github.io/textream-gaze/'
ACCOUNT = 'io.github.aniket-pd.textream.gaze'
PROJECT = Path('Textream/Textream.xcodeproj/project.pbxproj')
FEED = Path('docs/appcast.xml')
SPARKLE = Path('Textream/build/sparkle')
TOOL_VERSION = '2.10.1'
TOOL_DIGEST = '1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27'
NS = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'


def run(*args):
    subprocess.run(args, check=True)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def spark_tools():
    archive = SPARKLE / f'Sparkle-{TOOL_VERSION}.tar.xz'
    SPARKLE.mkdir(parents=True, exist_ok=True)
    if not archive.exists():
        run('gh', 'release', 'download', TOOL_VERSION, '-R', 'sparkle-project/Sparkle',
            '-p', archive.name, '-D', SPARKLE)
    require(digest(archive) == TOOL_DIGEST, 'Sparkle tool archive mismatch')
    # Check the installed tools without replacing Keychain-approved binaries.
    with tempfile.TemporaryDirectory() as tmp:
        run('tar', '-xf', archive, '-C', tmp)
        if not (SPARKLE / 'bin').exists():
            run('tar', '-xf', archive, '-C', SPARKLE)
        for tool in ['bin/generate_keys', 'bin/generate_appcast']:
            require(digest(SPARKLE / tool) == digest(Path(tmp) / tool), 'Sparkle tool mismatch')
    public = output(SPARKLE / 'bin/generate_keys', '--account', ACCOUNT, '-p')
    require(public == plistlib.loads(Path('Textream/Info.plist').read_bytes())['SUPublicEDKey'],
            'Release signing key does not match the embedded public key.')


def current():
    project = PROJECT.read_text()
    return (re.search(r'MARKETING_VERSION = ([\d.]+);', project)[1],
            int(re.search(r'CURRENT_PROJECT_VERSION = (\d+);', project)[1]))


def bump(version):
    old, build = current()
    require(tuple(map(int, version.split('.'))) > tuple(map(int, old.split('.'))),
            'Use a higher version. For an interrupted build, use resume.')
    src = PROJECT.read_text()
    for key, before, after in [('MARKETING_VERSION', old, version),
                               ('CURRENT_PROJECT_VERSION', build, build + 1)]:
        token = f'{key} = {before};'
        require(src.count(token) == 3, 'Review Mac build configurations')
        src = src.replace(token, f'{key} = {after};')
    PROJECT.write_text(src)
    for file in [Path('docs/index.html'), Path('README.md')]:
        file.write_text(file.read_text().replace('/v'+old+'/', '/v'+version+'/')
                        .replace('/tag/v'+old, '/tag/v'+version)
                        .replace('Version '+old, 'Version '+version)
                        .replace('Gaze '+old+' for Mac', 'Gaze '+version+' for Mac'))
    privacy = Path('PRIVACY.txt')
    privacy.write_text(re.sub(r'^Textream Gaze [\d.]+ ·', f'Textream Gaze {version} ·', privacy.read_text()))


def build():
    profile = os.environ.get('NOTARY_PROFILE')
    require(profile, 'Set NOTARY_PROFILE to your notarytool Keychain profile name.')
    identity = os.environ.get('SIGN_ID')
    if not identity:
        ids = re.findall(r'([0-9A-F]{40}) "Developer ID Application:', output('security', 'find-identity', '-v', '-p', 'codesigning'))
        require(len(ids) == 1, 'Set SIGN_ID to your Developer ID Application certificate fingerprint.')
        identity = ids[0]
    os.environ['SIGN_ID'] = identity
    run('./Textream/build.sh')
    result = output('xcrun', 'notarytool', 'submit', dmg, '--keychain-profile', profile,
                    '--wait', '--output-format', 'json')
    (out / 'notary.json').write_text(result)
    print(result)
    require(json.loads(result)['status'] == 'Accepted', 'Notarization failed. Review the notarytool log.')
    run('xcrun', 'stapler', 'staple', dmg)


def verify(feed):
    run('hdiutil', 'verify', '-quiet', dmg)
    run('codesign', '--verify', '--strict', dmg)
    run('xcrun', 'stapler', 'validate', dmg)
    with tempfile.TemporaryDirectory() as mount:
        run('hdiutil', 'attach', '-quiet', '-nobrowse', '-readonly', '-mountpoint', mount, dmg)
        try:
            app = Path(mount) / 'Textream Gaze.app'
            run('codesign', '--verify', '--deep', '--strict', app)
            run('spctl', '--assess', '--type', 'execute', '-vv', app)
            run('lipo', app / 'Contents/MacOS/Textream Gaze', '-verify_arch', 'arm64', 'x86_64')
            info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
            require(info['CFBundleIdentifier'] == ACCOUNT and info['SUFeedURL'] == SITE + FEED.name
                    and info['SURequireSignedFeed'] and info['SUVerifyUpdateBeforeExtraction']
                    and (info['CFBundleShortVersionString'], int(info['CFBundleVersion'])) == current(),
                    'Unexpected release identity, version, or updater settings.')
            require(digest(app / 'Contents/Resources/Privacy-and-Licenses.txt') ==
                    digest(Path('docs/Privacy-and-Licenses.txt')), 'Privacy notices differ')
        finally:
            run('hdiutil', 'detach', '-quiet', mount)
    data = feed.read_bytes()
    item = XML.fromstring(data).find('channel/item')
    enclosure = item.find('enclosure')
    require(item.findtext(NS+'version') == str(current()[1]) and
            item.findtext(NS+'shortVersionString') == version and
            enclosure.get('url') == prefix + dmg.name and
            int(enclosure.get('length')) == dmg.stat().st_size, 'Unexpected feed metadata')
    signature = re.search(rb'<!-- sparkle-signatures:\nedSignature: (\S+)\nlength: (\d+)\n-->\s*$', data)
    require(signature and signature.start() == int(signature[2]), 'Invalid feed signature block')
    run('xcrun', 'swift', 'tools/VerifyUpdate.swift', info['SUPublicEDKey'],
        enclosure.get(NS+'edSignature'), signature[1].decode(), dmg, feed)


def finish():
    shutil.copyfile('Textream/Textream/Resources/Privacy-and-Licenses.txt','docs/Privacy-and-Licenses.txt')
    stage = out / 'feed'
    stage.mkdir(exist_ok=True)
    signed = stage / FEED.name
    if not signed.exists() or not (stage/dmg.name).exists() or digest(stage/dmg.name) != digest(dmg):
        signed.unlink(missing_ok=True)
        shutil.copyfile(dmg, stage / dmg.name)
        run(SPARKLE/'bin/generate_appcast', '--account', ACCOUNT, '--maximum-deltas', '0',
            '--download-url-prefix', prefix, '--link', SITE, stage)
    verify(signed)
    shutil.copyfile(signed, FEED)
    run('python3', 'package-source.py')
    sums.write_text(''.join(f'{digest(f)}  {f.name}\n' for f in [dmg, source]))
    print('Prepared', out, 'Review and commit the release changes before publishing.')


def publish(notes):
    require(notes and notes.is_file() and notes.read_text().strip(), 'Supply --notes FILE')
    require(not output('git', 'status', '--porcelain'), 'Commit your reviewed changes first')
    require(output('git', 'remote', 'get-url', 'origin') in
            [f'https://github.com/{REPO}.git', f'git@github.com:{REPO}.git'], 'Wrong remote')
    run('git', 'fetch', 'origin', 'main', '--tags')
    run('git', 'merge-base', '--is-ancestor', 'origin/main', 'HEAD')
    require(not output('git', 'tag', '-l', tag), 'Tag exists. Do not replace a published release.')
    verify(FEED)
    require(sums.read_text() == ''.join(f'{digest(f)}  {f.name}\n' for f in [dmg, source]), 'Checksum mismatch')
    with zipfile.ZipFile(source) as archive:
        for name in archive.namelist():
            require(archive.read(name) == Path(name.split('/', 1)[1]).read_bytes(), 'Source changed: '+name)
    run('git', 'push', 'origin', 'HEAD:refs/tags/'+tag)
    run('gh', 'release', 'create', tag, dmg, source, sums, '-R', REPO, '--verify-tag',
        '--latest', '--title', f'Textream Gaze {version} for Mac', '--notes-file', notes)
    # Expose the new feed only after verifying the hosted artifacts.
    with tempfile.TemporaryDirectory() as tmp:
        run('gh', 'release', 'download', tag, '-R', REPO, '-D', tmp)
        for file in [dmg, source, sums]:
            require(digest(Path(tmp)/file.name) == digest(file), 'Hosted file mismatch')
    run('git', 'push', 'origin', 'HEAD:refs/heads/main')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('action', choices=['prepare', 'resume', 'finish', 'verify', 'publish'])
    cli.add_argument('version')
    cli.add_argument('--notes', type=Path)
    args = cli.parse_args()
    version = args.version
    require(re.fullmatch(r'\d+\.\d+\.\d+', version), 'Expected a version like 1.1.1')
    tag = 'v'+version
    prefix = f'https://github.com/{REPO}/releases/download/{tag}/'
    out = Path('Textream/build/release-'+version).resolve()
    os.environ['RELEASE_OUT'] = str(out)
    dmg, source, sums = [out/f for f in ('Textream-Gaze.dmg','Textream-Gaze-source.zip','SHA256SUMS.txt')]
    if args.action == 'prepare':
        require(not output('git','status','--porcelain'), 'Start from a clean checkout')
        require(os.environ.get('NOTARY_PROFILE'), 'Set NOTARY_PROFILE before preparing')
        spark_tools()
        bump(version)
    require(current()[0] == version, 'Version mismatch')
    if args.action in ('prepare', 'resume', 'finish'):
        if args.action != 'prepare':
            spark_tools()
        if args.action != 'finish':
            build()
        finish()
    elif args.action == 'verify':
        verify(FEED)
    else:
        publish(args.notes)
