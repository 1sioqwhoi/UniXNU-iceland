#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Read-only host preflight for OnePlus Pad 3 Pro (OPD2513 / iceland).

This helper never writes partitions, never switches slots, and never flashes
boot images. Destructive fastboot/adb commands are refused. Default mode is a
dry-run plan. Use --self-test on a machine with no tablet attached.

Safety policy is specific to iceland (active stock Android slot _b). It is not
copied from SM8750 installers, whose slot and boot_a rules differ.
"""
from __future__ import annotations

import argparse
import re
import shutil
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ALLOWED_MODELS = frozenset({'OPD2513', 'OP6547L1', 'iceland'})
REFUSED_MODELS = frozenset({
    'OPD2413', 'OPD2409', 'OPD2415',  # Pad 2 Pro / Pad 4 Pro / Pad 3 (SM8750)
    'OPD2514',  # 12 GB Pad 3 Pro variant recorded as a different baseline
})
STOCK_SLOT = 'b'
FORBIDDEN_PARTITIONS = frozenset({
    'boot', 'boot_a', 'boot_b', 'init_boot', 'init_boot_a', 'init_boot_b',
    'vendor_boot', 'vendor_boot_a', 'vendor_boot_b', 'vbmeta', 'vbmeta_a',
    'vbmeta_b', 'abl', 'abl_a', 'abl_b', 'xbl', 'xbl_a', 'xbl_b',
})
WRITE_VERBS = frozenset({'erase', 'flash', 'format', 'delete', 'wipe'})


class PreflightError(Exception):
    """A safety or identity check failed."""


def load_board():
    board = tomllib.loads((ROOT / 'board.toml').read_text())
    userdata = board['userdata']
    first = int(userdata['first_lba'])
    last = int(userdata['last_lba'])
    lba_bytes = int(userdata['lba_bytes'])
    sectors = last - first + 1
    size_gib = sectors * lba_bytes / (1 << 30)
    return {
        'name': board['board']['name'],
        'soc': board['board']['soc'],
        'first_lba': first,
        'last_lba': last,
        'lba_bytes': lba_bytes,
        'sectors': sectors,
        'size_gib': size_gib,
    }


def normalize_model(value: str) -> str:
    return value.strip().upper().replace('-', '').replace('_', '')


def check_model(product: str | None, board_name: str | None = None) -> str:
    candidates = [v for v in (product, board_name) if v]
    if not candidates:
        raise PreflightError('no product/model string given; refuse to guess the tablet')
    normalized = [normalize_model(v) for v in candidates]
    allowed = {normalize_model(v) for v in ALLOWED_MODELS}
    refused = {normalize_model(v) for v in REFUSED_MODELS}
    for raw, item in zip(candidates, normalized):
        if item in refused or raw.strip().upper() in REFUSED_MODELS:
            raise PreflightError(
                f'refused model {raw!r}: this repository is OPD2513 / OP6547L1 only; '
                'do not reuse SM8750 Pad 2 Pro images or installers'
            )
        if item in allowed or raw.strip().lower() in {m.lower() for m in ALLOWED_MODELS}:
            return raw
    raise PreflightError(
        f'unsupported model {candidates!r}; expected OPD2513 or OP6547L1'
    )


def check_slot(current_slot: str | None) -> str:
    if current_slot is None or not str(current_slot).strip():
        raise PreflightError('current-slot is unknown; refuse to continue')
    slot = str(current_slot).strip().lower().lstrip('_')
    if slot != STOCK_SLOT:
        raise PreflightError(
            f'current-slot is {current_slot!r}; stock Android on this baseline is slot _b. '
            'Do not switch to slot a or overwrite stock partitions without a verified backup'
        )
    return slot


def check_unlocked(unlocked: str | None) -> None:
    if unlocked is None:
        raise PreflightError('bootloader unlock state is unknown')
    value = str(unlocked).strip().lower()
    if value not in {'yes', 'true', '1'}:
        raise PreflightError(f'bootloader is not unlocked ({unlocked!r})')


def check_userspace(is_userspace: str | None) -> None:
    if is_userspace is None:
        return
    value = str(is_userspace).strip().lower()
    if value in {'yes', 'true', '1'}:
        raise PreflightError('device is in fastbootd; reboot to bootloader fastboot first')


def tokenize_command(command: str | list[str]) -> list[str]:
    if isinstance(command, list):
        return [str(part) for part in command]
    return [part for part in re.split(r'\s+', command.strip()) if part]


def guard_command(command: str | list[str]) -> list[str]:
    args = tokenize_command(command)
    if not args:
        raise PreflightError('empty command')
    lowered = [a.lower() for a in args]
    joined = ' '.join(lowered)

    if '--set-active=a' in joined or re.search(r'--set-active\s+a\b', joined):
        raise PreflightError('refusing to switch the active slot to a')
    if 'set_active' in lowered and 'a' in lowered:
        raise PreflightError('refusing to switch the active slot to a')

    verb = None
    for token in lowered:
        if token in WRITE_VERBS:
            verb = token
            break
    if verb:
        partitions = [tok for tok in lowered if tok in FORBIDDEN_PARTITIONS or tok.startswith('boot')]
        if partitions or verb in {'erase', 'flash', 'format'}:
            target = partitions[0] if partitions else 'storage'
            raise PreflightError(
                f'refusing destructive command ({verb} {target}). '
                'This preflight is read-only; trial-boot with fastboot boot <image> only'
            )
    if 'oem' in lowered and 'unlock' in lowered:
        raise PreflightError('refusing oem unlock; unlock the bootloader yourself before using this repo')
    return args


def host_tools() -> dict[str, str | None]:
    return {name: shutil.which(name) for name in ('python3', 'git', 'adb', 'fastboot')}


def plan_lines(board: dict) -> list[str]:
    tools = host_tools()
    lines = [
        'iceland preflight dry-run (read-only, no device writes)',
        f"board={board['name']} soc={board['soc']}",
        f"unixnu LBA {board['first_lba']}..{board['last_lba']} "
        f"({board['sectors']} x {board['lba_bytes']} B = {board['size_gib']:.3f} GiB)",
        'lookup unixnu by GPT name; do not hard-code sda numbers',
        f'stock Android slot _{STOCK_SLOT}; refuse switching to slot a',
        'refuse models: ' + ', '.join(sorted(REFUSED_MODELS)),
        'allow models: ' + ', '.join(sorted(ALLOWED_MODELS)),
        'anti-rollback: do not take ColorOS/Android OTA updates after unlocking or installing; '
        'a newer bootloader can close fastboot and strand recovery',
        'Apple ID / iCloud / DRM patches are out of scope for this repository',
    ]
    for name, path in tools.items():
        lines.append(f'host {name}: {path or "NOT FOUND"}')
    lines.append('planned read-only checks if a tablet is later attached:')
    lines.append('  adb shell getprop ro.product.model')
    lines.append('  fastboot getvar product')
    lines.append('  fastboot getvar current-slot')
    lines.append('  fastboot getvar unlocked')
    lines.append('  fastboot getvar is-userspace')
    lines.append('refused examples: fastboot erase boot_a | fastboot flash boot_a boot.img | fastboot --set-active=a')
    lines.append('allowed trial: fastboot boot <out-dir>/boot.img')
    return lines


def self_test() -> None:
    board = load_board()
    assert board['name'] == 'iceland'
    assert board['soc'] == 'SM8850P'
    assert board['first_lba'] == 45801216
    assert board['last_lba'] == 124444415
    assert board['lba_bytes'] == 4096
    assert abs(board['size_gib'] - 300.0) < 0.001

    assert check_model('OPD2513') == 'OPD2513'
    assert check_model('opd2513') == 'opd2513'
    assert check_model('OP6547L1') == 'OP6547L1'
    for bad in ('OPD2413', 'OPD2415', 'OPD2409', 'OPD2514', 'unknown'):
        try:
            check_model(bad)
        except PreflightError:
            pass
        else:
            raise AssertionError(f'model {bad} should be refused')

    assert check_slot('b') == 'b'
    assert check_slot('_b') == 'b'
    for bad_slot in ('a', '_a', '', None):
        try:
            check_slot(bad_slot)
        except PreflightError:
            pass
        else:
            raise AssertionError(f'slot {bad_slot!r} should be refused')

    check_unlocked('yes')
    try:
        check_unlocked('no')
    except PreflightError:
        pass
    else:
        raise AssertionError('locked bootloader should be refused')

    check_userspace('no')
    try:
        check_userspace('yes')
    except PreflightError:
        pass
    else:
        raise AssertionError('fastbootd should be refused')

    refused = [
        'fastboot erase boot_a',
        'fastboot flash boot_a boot.img',
        'fastboot --set-active=a',
        'fastboot --set-active a',
        ['fastboot', 'erase', 'init_boot_b'],
        'fastboot oem unlock',
    ]
    for cmd in refused:
        try:
            guard_command(cmd)
        except PreflightError:
            pass
        else:
            raise AssertionError(f'command should be refused: {cmd}')

    guard_command('fastboot boot out/boot.img')
    guard_command('fastboot getvar current-slot')
    guard_command('adb shell getprop ro.product.model')
    print('iceland-preflight self-test OK')


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--self-test', action='store_true', help='run offline safety tests and exit')
    parser.add_argument('--dry-run', action='store_true', default=True,
                        help='print the read-only plan (default)')
    parser.add_argument('--product', help='optional product/model string to validate')
    parser.add_argument('--slot', help='optional current-slot value to validate')
    parser.add_argument('--unlocked', help='optional unlocked getvar to validate')
    parser.add_argument('--userspace', help='optional is-userspace getvar to validate')
    parser.add_argument('--guard', nargs=argparse.REMAINDER,
                        help='refuse the given command if it is destructive')
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    try:
        if args.self_test:
            self_test()
            return 0
        board = load_board()
        if args.guard:
            guard_command(args.guard)
            print('command allowed by read-only policy:', ' '.join(args.guard))
            return 0
        if args.product:
            print('model OK:', check_model(args.product))
        if args.slot:
            print('slot OK:', check_slot(args.slot))
        if args.unlocked:
            check_unlocked(args.unlocked)
            print('bootloader unlocked')
        if args.userspace:
            check_userspace(args.userspace)
            print('bootloader fastboot (not fastbootd)')
        print('\n'.join(plan_lines(board)))
        return 0
    except PreflightError as error:
        print(f'preflight refused: {error}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
