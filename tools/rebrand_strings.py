#!/usr/bin/env python3
# Replaces the product name “iTerm2” in the user-visible strings of a built app bundle,
# for renamed builds made by tools/make_renamed_app.sh.
#
# Three sources of text are covered:
#   - Info.plist and InfoPlist.strings permission prompts (the *UsageDescription keys).
#   - Compiled <lang>.lproj/*.strings tables already in the bundle: values are rewritten.
#   - English, the development language, has no compiled tables because the text lives in
#     nibs and in code as default values. For every String Catalog (*.xcstrings) in the
#     repository, entries whose English value mentions the name are written to
#     en.lproj/<table>.strings, which AppKit and NSLocalizedString consult before falling
#     back to that text. Languages that lack a translation fall back to these too.
#
# Not covered: plural variations (.stringsdict) and text that is not localized at all.
#
# Usage: tools/rebrand_strings.py <app bundle> <new name> <repository root>

import glob
import json
import os
import plistlib
import re
import subprocess
import sys

# “iTerm2” as a word: not part of an identifier such as iTerm2SharedARC or a file name
# such as iTerm2.app, but still at the end of a sentence (“to iTerm2.”).
NAME = re.compile(r'(?<![A-Za-z0-9_])iTerm2(?![A-Za-z0-9_]|\.[A-Za-z0-9])')


def rebrand(text, new_name):
    return NAME.sub(new_name, text)


def load_strings(path):
    # Compiled tables may be in the old text format, which only plutil reads.
    subprocess.run(['plutil', '-convert', 'binary1', path], check=True)
    with open(path, 'rb') as f:
        return plistlib.load(f)


def save_strings(path, table):
    with open(path, 'wb') as f:
        plistlib.dump(table, f, fmt=plistlib.FMT_BINARY)


def rebranded_table(table, new_name, info_plist):
    # Info.plist also names files (the executable, icon, help book, scripting
    # definition), so only its permission prompts are rewritten there.
    def wanted(key, value):
        return isinstance(value, str) and (not info_plist or key.endswith('UsageDescription'))
    return {k: rebrand(v, new_name) if wanted(k, v) else v for k, v in table.items()}


def rewrite_info_plist(app, new_name):
    path = os.path.join(app, 'Contents', 'Info.plist')
    with open(path, 'rb') as f:
        info = plistlib.load(f)
    with open(path, 'wb') as f:
        plistlib.dump(rebranded_table(info, new_name, True), f)


def rewrite_compiled_tables(resources, new_name):
    changed = 0
    for path in glob.glob(os.path.join(resources, '*.lproj', '*.strings')):
        table = load_strings(path)
        updated = rebranded_table(table, new_name, os.path.basename(path) == 'InfoPlist.strings')
        if updated != table:
            save_strings(path, updated)
            changed += sum(1 for k in table if table[k] != updated[k])
    return changed


def english_overrides(repo):
    # Maps table name to {key: English value} for values that mention the name.
    tables = {}
    for path in glob.glob(os.path.join(repo, '**', '*.xcstrings'), recursive=True):
        if 'Build.noindex' in path or os.path.basename(path) == 'InfoPlist.xcstrings':
            continue
        table = os.path.splitext(os.path.basename(path))[0]
        with open(path) as f:
            catalog = json.load(f)
        for key, entry in catalog.get('strings', {}).items():
            unit = entry.get('localizations', {}).get('en', {}).get('stringUnit')
            # A key with no English unit is its own English text.
            value = unit.get('value') if unit else (key if not entry.get('localizations') else None)
            if value and NAME.search(value):
                tables.setdefault(table, {})[key] = value
    return tables


def write_english_tables(resources, repo, new_name):
    en = os.path.join(resources, 'en.lproj')
    os.makedirs(en, exist_ok=True)
    written = 0
    for table, entries in english_overrides(repo).items():
        path = os.path.join(en, table + '.strings')
        existing = load_strings(path) if os.path.exists(path) else {}
        for key, value in entries.items():
            existing.setdefault(key, value)
        save_strings(path, {k: rebrand(v, new_name) if isinstance(v, str) else v for k, v in existing.items()})
        written += len(entries)
    return written


def main():
    if len(sys.argv) != 4:
        sys.exit('usage: rebrand_strings.py <app bundle> <new name> <repository root>')
    app, new_name, repo = sys.argv[1:]
    resources = os.path.join(app, 'Contents', 'Resources')
    rewrite_info_plist(app, new_name)
    compiled = rewrite_compiled_tables(resources, new_name)
    english = write_english_tables(resources, repo, new_name)
    print(f'Rebranded {compiled} translated strings and {english} English strings to {new_name}')


def demo():
    assert rebrand('About iTerm2', 'TomT2') == 'About TomT2'
    assert rebrand('Welcome to iTerm2.', 'TomT2') == 'Welcome to TomT2.'
    assert rebrand('隐藏 iTerm2', 'TomT2') == '隐藏 TomT2'
    assert rebrand('iTerm2SharedARC', 'TomT2') == 'iTerm2SharedARC'
    assert rebrand('Open iTerm2.app', 'TomT2') == 'Open iTerm2.app'
    assert rebrand('iterm2.com', 'TomT2') == 'iterm2.com'


if __name__ == '__main__':
    demo()
    main()
