#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Offline host checks for UniXNU-iceland. No tablet required."""
from __future__ import annotations

import argparse
import py_compile
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FORBIDDEN_SUFFIXES = {
    '.img', '.bin', '.ipsw', '.dmg', '.aea', '.fw', '.mbn', '.tlv', '.elf',
    '.efi', '.fd', '.macho', '.o', '.a', '.so', '.dylib', '.ko', '.rom',
    '.zip', '.icns',
}


def fail(message: str) -> None:
    raise SystemExit(f'host-check failed: {message}')


def git_ls_files() -> list[str]:
    out = subprocess.check_output(['git', '-C', str(ROOT), 'ls-files'], text=True)
    return [line for line in out.splitlines() if line]


def check_series() -> None:
    series_path = ROOT / 'patches/xnu-12377/series'
    entries = [
        line.strip() for line in series_path.read_text().splitlines()
        if line.strip() and not line.startswith('#')
    ]
    if not entries:
        fail('patches/xnu-12377/series is empty')
    missing = [name for name in entries if not (series_path.parent / name).is_file()]
    if missing:
        fail('series entries missing files: ' + ', '.join(missing))
    print(f'series: {len(entries)} active patches, all files present')


def check_zero_binaries() -> None:
    bad = []
    for rel in git_ls_files():
        suffix = Path(rel).suffix.lower()
        if suffix in FORBIDDEN_SUFFIXES:
            bad.append(rel)
    if bad:
        fail('tracked files violate the zero-binary rule: ' + ', '.join(bad))
    print('zero-binary: no tracked firmware/image/object artifacts')


def check_python_syntax() -> None:
    paths = []
    for pattern in ('scripts/*.py', 'package/**/build*.py', 'package/build-iceland-*.py',
                    'tools/*/build.py', 'package/pogo/tests/*.py'):
        paths.extend(ROOT.glob(pattern))
    for path in sorted(set(paths)):
        py_compile.compile(str(path), doraise=True)
    print(f'python: compiled {len(set(paths))} build/test scripts')


def check_board_identity() -> None:
    board = (ROOT / 'board.toml').read_text()
    porting = (ROOT / 'porting.toml').read_text()
    if 'name = "iceland"' not in board or 'soc = "SM8850P"' not in board:
        fail('board.toml is not the iceland / SM8850P baseline')
    if 'name = "iceland"' not in porting or 'soc = "SM8850P"' not in porting:
        fail('porting.toml device identity does not match iceland / SM8850P')
    print('identity: board.toml and porting.toml agree on iceland / SM8850P')


def run_optional_self_tests(skip_pogo: bool) -> None:
    preflight = ROOT / 'scripts/iceland-preflight.py'
    if preflight.is_file():
        subprocess.run([sys.executable, str(preflight), '--self-test'], check=True)
    else:
        print('preflight: scripts/iceland-preflight.py not present, skipped')

    padaudio = ROOT / 'tools/PadAudio/build.sh'
    if padaudio.is_file() and 'self-test' in padaudio.read_text():
        print('padaudio: --self-test is present; skipped here because it needs UniXNU-sheng')

    if skip_pogo:
        print('pogo: skipped')
        return
    protocol = ROOT / 'package/pogo/tests/PogoProtocolTest.cpp'
    out = Path('/tmp/iceland-pogo-test')
    compilers = ['clang++', 'g++']
    compiled = False
    for compiler in compilers:
        if subprocess.run(['which', compiler], stdout=subprocess.DEVNULL).returncode:
            continue
        cmd = [compiler, '-std=c++17', '-O1', '-Wall', '-Wextra', '-Werror', str(protocol), '-o', str(out)]
        result = subprocess.run(cmd, cwd=ROOT)
        if result.returncode == 0:
            compiled = True
            break
    if not compiled:
        fail('could not compile package/pogo/tests/PogoProtocolTest.cpp')
    subprocess.run([str(out)], check=True)
    subprocess.run([sys.executable, str(ROOT / 'package/pogo/tests/test-power.py')], check=True)
    subprocess.run([sys.executable, str(ROOT / 'package/pogo/tests/test-wake.py')], check=True)
    print('pogo: host tests passed')


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--skip-pogo', action='store_true', help='skip compiler-backed pogo host tests')
    parser.add_argument('--self-test', action='store_true', help='alias for the default offline checks')
    args = parser.parse_args()
    check_series()
    check_zero_binaries()
    check_python_syntax()
    check_board_identity()
    run_optional_self_tests(skip_pogo=args.skip_pogo)
    print('host-check OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
