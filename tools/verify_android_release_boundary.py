#!/usr/bin/env python3
"""Check a built release variant for the known native debug-control boundary.

This is a structural check, not a runtime security or signing qualification.
"""

import argparse
import sys
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile

ANDROID = "{http://schemas.android.com/apk/res/android}"
DEBUG_DEX_DESCRIPTOR = b"Lcom/songjog/songjog/DebugMainActivity;"


def full_name(name, package):
    if name.startswith('.'):
        return package + name
    if '.' not in name:
        return package + '.' + name
    return name


def verify_manifest(path):
    root = ET.parse(path).getroot()
    package = root.get('package', 'com.songjog.songjog')
    application = root.find('application')
    if application is None:
        raise ValueError('missing application')
    if application.get(ANDROID + 'debuggable') == 'true':
        raise ValueError('release application is debuggable')
    # Inspect all elements and attributes, including aliases and targets.
    for element in root.iter():
        for value in element.attrib.values():
            if 'DebugMainActivity' in value or 'com.songjog/debug' in value:
                raise ValueError('debug control referenced by release manifest')
    launchers = []
    for element in application:
        if element.tag not in ('activity', 'activity-alias'):
            continue
        for intent in element.findall('intent-filter'):
            actions = {a.get(ANDROID + 'name') for a in intent.findall('action')}
            categories = {c.get(ANDROID + 'name') for c in intent.findall('category')}
            if 'android.intent.action.MAIN' in actions and 'android.intent.category.LAUNCHER' in categories:
                name = full_name(element.get(ANDROID + 'name', ''), package)
                target = full_name(element.get(ANDROID + 'targetActivity', ''), package) if element.tag == 'activity-alias' else name
                launchers.append((name, target, element.get(ANDROID + 'exported')))
    if launchers != [('com.songjog.songjog.MainActivity', 'com.songjog.songjog.MainActivity', 'true')]:
        raise ValueError(f'unexpected release launcher: {launchers!r}')


def verify_apk(path):
    with ZipFile(path) as apk:
        dex_files = [name for name in apk.namelist() if name.startswith('classes') and name.endswith('.dex') and '/' not in name]
        if not dex_files:
            raise ValueError('APK has no DEX files')
        for name in dex_files:
            if DEBUG_DEX_DESCRIPTOR in apk.read(name):
                raise ValueError(f'debug activity descriptor present in {name}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest', type=Path)
    parser.add_argument('apk', type=Path)
    args = parser.parse_args()
    try:
        verify_manifest(args.manifest)
        verify_apk(args.apk)
    except (OSError, ValueError, ET.ParseError) as exc:
        print(f'release boundary verification failed: {exc}', file=sys.stderr)
        return 1
    print('Release merged manifest and DEX passed structural debug-boundary checks')
    return 0


if __name__ == '__main__':
    sys.exit(main())
