"""Ad-hoc signing for the exported IPA.

TrollStore re-signs what it installs (its CoreTrust bypass), so the output
needs a structurally valid ad-hoc signature with the app's own entitlements
-- not the jailbreak entitlement set, some of which TrollStore refuses
(plainSigning in tweak/patcher/main.mm).  Whether a given signature state
installs and launches is NOT VERIFIED until it has run on a TrollStore
device; this module only produces the same state the on-device export does.
"""
import os
import plistlib
import shutil
import subprocess
import tempfile

from . import macho_info


class SigningError(RuntimeError):
    pass


def find_signer(preferred='auto'):
    if preferred in ('codesign', 'ldid'):
        return preferred if shutil.which(preferred) else None
    for candidate in ('codesign', 'ldid'):
        if shutil.which(candidate):
            return candidate
    return None


def sign_file(path, entitlements, signer):
    with tempfile.NamedTemporaryFile(suffix='.plist', delete=False) as f:
        plistlib.dump(entitlements or {}, f)
        ent_path = f.name
    try:
        if signer == 'ldid':
            cmd = ['ldid', '-S' + ent_path, '-Cadhoc', path]
        else:
            cmd = ['codesign', '-f', '-s', '-', '--entitlements', ent_path, path]
        result = subprocess.run(cmd, capture_output=True, text=True)
    finally:
        os.unlink(ent_path)
    if result.returncode != 0:
        raise SigningError('%s failed for %s: %s'
                           % (signer, path, (result.stderr or '').strip()[:300]))


def _macho_files(app):
    for dirpath, dirnames, filenames in os.walk(app):
        dirnames.sort()
        for name in sorted(filenames):
            path = os.path.join(dirpath, name)
            if os.path.islink(path):
                continue
            with open(path, 'rb') as f:
                if macho_info.is_macho(f.read(4)):
                    yield path


def _bundle_executable(bundle):
    info_path = os.path.join(bundle, 'Info.plist')
    try:
        with open(info_path, 'rb') as f:
            name = plistlib.load(f).get('CFBundleExecutable')
    except Exception:
        return None
    if name and os.path.isfile(os.path.join(bundle, name)):
        return os.path.join(bundle, name)
    return None


HOOK_ENTITLEMENTS = {
    'dynamic-codesigning': True,
    'get-task-allow': True,
    'com.apple.private.security.no-sandbox': True,
    'com.apple.private.skip-library-validation': True,
}


def sign_app(app, signer, hook_entitlements=False):
    """Sign every Mach-O, then nested bundles bottom-up, then the .app.

    Entitlements are read from each binary before anything is signed, since
    signing replaces the signature the entitlements came from."""
    if not signer:
        raise SigningError('no signer available (need codesign on macOS or ldid)')
    entitlements = {}
    for path in _macho_files(app):
        with open(path, 'rb') as f:
            data = f.read()
        ents = macho_info.plain_entitlements(data)
        if hook_entitlements and macho_info.is_executable(data):
            ents = dict(ents or {}, **HOOK_ENTITLEMENTS)
        entitlements[path] = ents
    signed = []
    for path in sorted(entitlements, key=lambda p: -p.count(os.sep)):
        sign_file(path, entitlements[path], signer)
        signed.append(os.path.relpath(path, app))
    bundles = []
    for dirpath, dirnames, _filenames in os.walk(app):
        for name in dirnames:
            if name.endswith(('.framework', '.appex', '.xpc')):
                bundles.append(os.path.join(dirpath, name))
    bundles.sort(key=lambda p: -p.count(os.sep))
    bundles.append(app)
    bundle_signed = []
    if signer == 'codesign':
        for bundle in bundles:
            executable = _bundle_executable(bundle)
            ents = entitlements.get(executable, {}) if executable else {}
            sign_file(bundle, ents, signer)
            bundle_signed.append(os.path.relpath(bundle, app))
    verify = None
    if signer == 'codesign':
        result = subprocess.run(['codesign', '--verify', '--strict', '--deep', app],
                                capture_output=True, text=True)
        verify = {'returncode': result.returncode,
                  'stderr': (result.stderr or '').strip()[:400]}
        if result.returncode != 0:
            raise SigningError('codesign --verify --strict --deep failed: %s'
                               % verify['stderr'])
    return {'signer': signer, 'files_signed': signed,
            'bundles_signed': bundle_signed, 'verify': verify,
            'trollstore_install': 'NOT VERIFIED'}
