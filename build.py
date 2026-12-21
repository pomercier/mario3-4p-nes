#!/usr/bin/env python3
"""
Super Mario Bros. 3 — 4 Players Simultaneous Co-op (NES) deterministic ROM builder.

Usage:
    python3 build.py "<original_smb3_rev1.nes>" "<output.nes>" [--vanilla] [--symbols] [--xdelta <out.xdelta>]
"""

from __future__ import annotations

import argparse
import hashlib
import os
import platform
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent
SRC_UPSTREAM_DIR = ROOT_DIR / "src" / "upstream"
SRC_DIR = ROOT_DIR / "src"
BUILD_WORK_DIR = ROOT_DIR / "build" / "work"
TOOLS_BIN_DIR = ROOT_DIR / "tools" / "bin"
NESASM_SRC_DIR = ROOT_DIR / "tools" / "vendor" / "nesasm" / "source"

# Verified official Super Mario Bros. 3 (USA) (Rev 1 / PRG1) hashes
EXPECTED_PRG_SIZE = 262144  # 256 KB (32 x 8KB banks)
EXPECTED_CHR_SIZE = 131072  # 128 KB (128 x 1KB banks)
EXPECTED_INES1_SHA256 = "4377a7f5e6eb50bdd2ac6f249bf1a7085500aca8eb41f38545c3a2731c51a579"
EXPECTED_BODY_SHA256 = "959fdd32c71735d6fb2bd16a646d39f4ee65623273dd035e6a968e991bd13ef8"
EXPECTED_PRG_SHA256 = "f4130ba655229d9999fa3b2c59984165810c9b9b125c43b1ff899872e7fedff4"
EXPECTED_CHR_SHA256 = "9a4b0b44031afd7d9574b23e4ef24daf1c06a140cfd19ad2db99bd6344780656"

INES1_HEADER_VANILLA = bytes.fromhex("4e45531a101040000000000000000000")
# Stock MMC3 (Mapper 4) NES 2.0 header for 512 KB PRG, 256 KB CHR, 8 KB WRAM, Four Score compatible
# iNES 1.0 header for 512 KB PRG (32 x 16KB) + 256 KB CHR (32 x 8KB) + Mapper 4 (H-mirroring):
# Byte 4 = $20 (32 x 16KB PRG = 512 KB)
# Byte 5 = $20 (32 x  8KB CHR = 256 KB)
# Byte 6 = $40 (Mapper 4 low nibble, H-mirroring)
# Byte 7 = $08 (NES 2.0 identifier, Mapper 4 high nibble = 0)
# Byte 10 = $07 (8 KB PRG-RAM / WRAM, 64 << 7 = 8192 bytes)
NES2_HEADER_MP = bytes([
    0x4E, 0x45, 0x53, 0x1A,
    0x20,  # 32 x 16KB PRG-ROM = 512 KB
    0x20,  # 32 x  8KB CHR-ROM = 256 KB
    0x40,  # Mapper 4 (MMC3), H mirroring, no battery, no trainer
    0x08,  # NES 2.0 header format
    0x00,  # Mapper MSB / submapper 0
    0x00,  # PRG/CHR MSB 0
    0x07,  # PRG-RAM = 8 KB (volatile WRAM, NES-TSROM)
    0x00,  # CHR-RAM = 0
    0x00,  # NTSC timing
    0x00,
    0x00,
    0x00,
])


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def inspect_input_rom(rom_path: Path) -> dict:
    if not rom_path.is_file():
        raise RuntimeError(f"Input ROM not found: {rom_path}")

    raw = rom_path.read_bytes()
    if len(raw) < 16 or raw[:4] != b"NES\x1a":
        raise RuntimeError(f"Invalid NES ROM header: {rom_path}")

    prg_16k = raw[4]
    chr_8k = raw[5]
    flags6 = raw[6]
    flags7 = raw[7]
    is_nes2 = (flags7 & 0x0C) == 0x08
    mapper = ((flags6 >> 4) & 0x0F) | (flags7 & 0xF0)
    has_trainer = bool(flags6 & 0x04)
    if has_trainer:
        raise RuntimeError("ROMs with 512-byte trainers are not supported.")

    prg_size = prg_16k * 16384
    chr_size = chr_8k * 8192
    if len(raw) != 16 + prg_size + chr_size:
        raise RuntimeError(f"ROM length mismatch: got {len(raw)}, expected {16 + prg_size + chr_size}")
    if mapper != 4 or prg_size != EXPECTED_PRG_SIZE or chr_size != EXPECTED_CHR_SIZE:
        raise RuntimeError(
            f"Unsupported ROM config: mapper={mapper}, PRG={prg_size}, CHR={chr_size}. "
            "Expected Super Mario Bros. 3 (USA) (Rev 1): Mapper 4 (MMC3), 256KB PRG, 128KB CHR."
        )

    body = raw[16:]
    prg = body[:prg_size]
    chr_data = body[prg_size:]

    full_sha = sha256_bytes(raw)
    body_sha = sha256_bytes(body)
    prg_sha = sha256_bytes(prg)
    chr_sha = sha256_bytes(chr_data)
    ines1_sha = sha256_bytes(INES1_HEADER_VANILLA + body)

    if body_sha != EXPECTED_BODY_SHA256:
        raise RuntimeError(
            "Input ROM is not Super Mario Bros. 3 (USA) (Rev 1 / PRG1)!\n"
            f"  Got PRG+CHR SHA-256 : {body_sha}\n"
            f"  Expected            : {EXPECTED_BODY_SHA256}"
        )

    return {
        "path": rom_path,
        "format": "NES 2.0" if is_nes2 else "iNES 1.0",
        "mapper": mapper,
        "prg_size": prg_size,
        "chr_size": chr_size,
        "full_sha256": full_sha,
        "ines1_sha256": ines1_sha,
        "body_sha256": body_sha,
        "prg_sha256": prg_sha,
        "chr_sha256": chr_sha,
        "prg": prg,
        "chr": chr_data,
    }


def ensure_nesasm() -> Path:
    exe_name = "nesasm.exe" if platform.system() == "Windows" else "nesasm"
    local_bin = TOOLS_BIN_DIR / exe_name
    if local_bin.is_file() and os.access(local_bin, os.X_OK):
        return local_bin
    which_bin = shutil.which("nesasm")
    if which_bin:
        return Path(which_bin)
    if NESASM_SRC_DIR.is_dir():
        subprocess.run(["make", "-C", str(NESASM_SRC_DIR), "CFLAGS=-O2"], check=True)
        built = NESASM_SRC_DIR.parent / "nesasm"
        TOOLS_BIN_DIR.mkdir(parents=True, exist_ok=True)
        shutil.copy2(built, local_bin)
        return local_bin
    raise RuntimeError("nesasm assembler not found.")


def rewrite_chr_includes(asm_text: str, prg_banks_8k: int, chr_banks_8k: int, chr_bin_prefix: str = "chr_bank_") -> str:
    """Replace all `.incchr "CHR/chrXXX.pcx"` lines with explicit 8KB `.bank` + `.incbin` chunks."""
    lines = asm_text.splitlines()
    out_lines: list[str] = []
    replaced = False
    for line in lines:
        if re.match(r'^\s*\.incchr\s+"CHR/chr\d+\.pcx"', line):
            if not replaced:
                replaced = True
                out_lines.append("; CHR-ROM dynamically extracted from user-supplied original SMB3 ROM")
                for b in range(chr_banks_8k):
                    out_lines.append(f"\t.bank {prg_banks_8k + b}")
                    out_lines.append("\t.org $0000")
                    out_lines.append(f'\t.incbin "{chr_bin_prefix}{b:02d}.bin"')
            continue
        out_lines.append(line)
    return "\n".join(out_lines) + "\n"


def write_chr_chunks(work_dir: Path, chr_data: bytes, prefix: str = "chr_bank_") -> int:
    assert len(chr_data) % 8192 == 0
    n_banks = len(chr_data) // 8192
    for b in range(n_banks):
        (work_dir / f"{prefix}{b:02d}.bin").write_bytes(chr_data[b * 8192 : (b + 1) * 8192])
    return n_banks


def export_fceux_nl_from_fns(fns_path: Path, sym_dir: Path) -> int:
    """Export nesasm .fns symbol table to a clean JSON/lookup file and FCEUX .nl RAM/fixed-ROM symbols."""
    if not fns_path.is_file():
        return 0
    sym_dir.mkdir(parents=True, exist_ok=True)
    ram_lines: list[str] = []
    sym_map: dict[str, str] = {}
    for line in fns_path.read_text(errors="replace").splitlines():
        m = re.match(r"^([A-Za-z0-9_.]+)\s*=\s*\$([0-9A-Fa-f]{4})", line.strip())
        if not m:
            continue
        name, addr_hex = m.group(1), m.group(2).upper()
        addr = int(addr_hex, 16)
        sym_map[name] = f"0x{addr_hex}"
        if addr < 0x8000:
            ram_lines.append(f"${addr_hex}#{name}#")
    (sym_dir / "symbols.json").write_text(
        "{\n" + ",\n".join(f'  "{k}": {int(v, 16)}' for k, v in sorted(sym_map.items())) + "\n}\n"
    )
    (sym_dir / "smb3.ram.nl").write_text("\n".join(ram_lines) + "\n")
    return len(sym_map)


def verify_output_rom(rom_bytes: bytes, expected_prg: int, expected_chr: int) -> dict:
    if len(rom_bytes) < 16 or rom_bytes[:4] != b"NES\x1a":
        raise RuntimeError("Generated ROM has invalid NES header.")
    prg_size = rom_bytes[4] * 16384
    chr_size = rom_bytes[5] * 8192
    mapper = ((rom_bytes[6] >> 4) & 0x0F) | (rom_bytes[7] & 0xF0)
    if prg_size != expected_prg or chr_size != expected_chr:
        raise RuntimeError(
            f"Size mismatch: got PRG={prg_size}, CHR={chr_size}; expected PRG={expected_prg}, CHR={expected_chr}"
        )
    if len(rom_bytes) != 16 + prg_size + chr_size:
        raise RuntimeError(f"Byte length mismatch: {len(rom_bytes)} != {16 + prg_size + chr_size}")
    if mapper != 4:
        raise RuntimeError(f"Mapper mismatch: got {mapper}, expected 4 (MMC3)")

    prg = rom_bytes[16 : 16 + prg_size]
    nmi, reset, irq = struct.unpack("<HHH", prg[-6:])
    if not (0xE000 <= nmi <= 0xFFF9 and 0xE000 <= reset <= 0xFFF9 and 0xE000 <= irq <= 0xFFF9):
        raise RuntimeError(
            f"Invalid 6502 vectors in fixed bank: NMI=${nmi:04X}, RESET=${reset:04X}, IRQ=${irq:04X}"
        )
    return {
        "size": len(rom_bytes),
        "mapper": mapper,
        "prg_size": prg_size,
        "chr_size": chr_size,
        "nmi": nmi,
        "reset": reset,
        "irq": irq,
        "sha256": sha256_bytes(rom_bytes),
        "prg_sha256": sha256_bytes(prg),
        "chr_sha256": sha256_bytes(rom_bytes[16 + prg_size :]),
    }


def stage_work_tree(work_dir: Path, orig_chr: bytes, multiplayer: bool) -> str:
    if work_dir.exists():
        shutil.rmtree(work_dir)
    work_dir.mkdir(parents=True, exist_ok=True)

    # Copy upstream PRG tree
    shutil.copytree(SRC_UPSTREAM_DIR / "PRG", work_dir / "PRG")

    if not multiplayer:
        n_chr = write_chr_chunks(work_dir, orig_chr)
        asm_text = (SRC_UPSTREAM_DIR / "smb3.asm").read_text(errors="replace")
        (work_dir / "smb3.asm").write_text(rewrite_chr_includes(asm_text, prg_banks_8k=32, chr_banks_8k=n_chr))
        return "smb3.asm"

    # Multiplayer build: copy overrides/multiplayer modules and dynamically build 256 KB CHR
    for subdir in ("multiplayer", "hardware", "overrides"):
        sub_path = SRC_DIR / subdir
        if sub_path.is_dir():
            if subdir == "overrides":
                shutil.copytree(sub_path, work_dir / "PRG", dirs_exist_ok=True)
            else:
                shutil.copytree(sub_path, work_dir / subdir, dirs_exist_ok=True)

    # Build 256 KB multiplayer CHR dynamically from user's original 128 KB CHR
    chr_builder_dir = ROOT_DIR / "tools" / "builder"
    if str(chr_builder_dir) not in sys.path:
        sys.path.insert(0, str(chr_builder_dir))
    import apply_hooks  # type: ignore
    import chr_packer  # type: ignore

    apply_hooks.apply_all_hooks(work_dir)
    mp_chr = chr_packer.build_multiplayer_chr(orig_chr)

    assert len(mp_chr) == 262144, f"Expected 256 KB multiplayer CHR, got {len(mp_chr)}"
    n_chr = write_chr_chunks(work_dir, mp_chr)

    mp_entry = SRC_DIR / "smb3_4p.asm"
    if not mp_entry.is_file():
        raise RuntimeError(f"Multiplayer entry file not found: {mp_entry}")

    asm_text = mp_entry.read_text(errors="replace")
    (work_dir / "smb3_4p.asm").write_text(rewrite_chr_includes(asm_text, prg_banks_8k=64, chr_banks_8k=n_chr))
    return "smb3_4p.asm"


def _make_ips_patch(src: bytes, dst: bytes) -> bytes:
    """Generate a standard IPS patch (supports expansion up to 16 MB)."""
    out = bytearray(b"PATCH")
    n, i = len(dst), 0
    while i < n:
        if i < len(src) and src[i] == dst[i]:
            i += 1
            continue
        start = i
        while i < n and (i - start) < 0xFFFF:
            if i < len(src) and src[i] == dst[i]:
                m = 0
                while (i + m) < len(src) and (i + m) < n and src[i + m] == dst[i + m] and m < 8:
                    m += 1
                if m >= 7:
                    break
            i += 1
        if start == 0x454F46:  # Never collide with IPS "EOF" sentinel
            start -= 1
        chunk = dst[start:i]
        out.extend(start.to_bytes(3, "big"))
        out.extend(len(chunk).to_bytes(2, "big"))
        out.extend(chunk)
    out.extend(b"EOF")
    return bytes(out)


def _apply_ips_patch(src: bytes, patch: bytes) -> bytes:
    """Apply a standard IPS patch in memory (for round-trip verification)."""
    if patch[:5] != b"PATCH":
        raise RuntimeError("Invalid IPS header.")
    buf = bytearray(src)
    pos = 5
    while patch[pos : pos + 3] != b"EOF":
        off = int.from_bytes(patch[pos : pos + 3], "big")
        sz = int.from_bytes(patch[pos + 3 : pos + 5], "big")
        pos += 5
        if sz == 0:
            rl = int.from_bytes(patch[pos : pos + 2], "big")
            val = patch[pos + 2]
            pos += 3
            if off + rl > len(buf):
                buf.extend(b"\x00" * (off + rl - len(buf)))
            buf[off : off + rl] = bytes([val]) * rl
        else:
            data = patch[pos : pos + sz]
            pos += sz
            if off + sz > len(buf):
                buf.extend(b"\x00" * (off + sz - len(buf)))
            buf[off : off + sz] = data
    return bytes(buf)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build Super Mario Bros. 3 - 4 Players (NES) ROM from an original USA Rev 1 ROM."
    )
    parser.add_argument("input_rom", help="Path to original Super Mario Bros. 3 (USA) (Rev 1).nes")
    parser.add_argument(
        "output_rom",
        nargs="?",
        default="Super Mario Bros. 3 - 4 Players.nes",
        help="Destination .nes ROM path (default: Super Mario Bros. 3 - 4 Players.nes)",
    )
    parser.add_argument("--vanilla", action="store_true", help="Build unmodified vanilla baseline ROM")
    parser.add_argument("--symbols", action="store_true", help="Export symbol map & FCEUX .nl files")
    parser.add_argument("--xdelta", type=str, default=None, help="Emit verified xdelta3 patch against input_rom")
    parser.add_argument("--ips", type=str, default=None, help="Emit verified IPS patch against input_rom")
    args = parser.parse_args(argv)

    input_path = Path(args.input_rom).resolve()
    output_path = Path(args.output_rom).resolve()

    print(f"[1/6] Inspecting original ROM: {input_path}")
    info = inspect_input_rom(input_path)
    print(f"      Format   : {info['format']} (Mapper {info['mapper']} MMC3, 256KB PRG, 128KB CHR)")
    print(f"      File SHA : {info['full_sha256']}")
    print(f"      iNES1 SHA: {info['ines1_sha256']}")
    print(f"      CHR SHA  : {info['chr_sha256']}")

    print("[2/6] Checking assembler toolchain (nesasm)...")
    nesasm = ensure_nesasm()
    print(f"      Assembler: {nesasm}")

    multiplayer = not args.vanilla
    print("[3/6] Staging sources and extracting original CHR resources...")
    entry_asm = stage_work_tree(BUILD_WORK_DIR, info["chr"], multiplayer=multiplayer)

    print(f"[4/6] Assembling {entry_asm}...")
    res = subprocess.run(
        [str(nesasm), "-s", "-l", "0", entry_asm],
        cwd=BUILD_WORK_DIR,
        capture_output=True,
        text=True,
    )
    built_nes = BUILD_WORK_DIR / Path(entry_asm).with_suffix(".nes").name
    built_fns = BUILD_WORK_DIR / Path(entry_asm).with_suffix(".fns").name
    if res.returncode != 0 or not built_nes.is_file():
        print(res.stdout)
        print(res.stderr, file=sys.stderr)
        raise RuntimeError(f"nesasm failed (rc={res.returncode}, output_exists={built_nes.is_file()})")
    rom_bytes = built_nes.read_bytes()

    if multiplayer:
        # Upgrade nesasm's iNES 1.0 header to clean NES 2.0 header declaring 8 KB WRAM (NES-TSROM)
        rom_bytes = NES2_HEADER_MP + rom_bytes[16:]
        expected_prg, expected_chr = 524288, 262144
    else:
        expected_prg, expected_chr = 262144, 131072

    print("[5/6] Verifying hardware constraints and 6502 interrupt vectors...")
    out_info = verify_output_rom(rom_bytes, expected_prg=expected_prg, expected_chr=expected_chr)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_dest = output_path.with_suffix(output_path.suffix + ".tmp")
    tmp_dest.write_bytes(rom_bytes)
    tmp_dest.replace(output_path)

    if args.symbols:
        sym_dir = ROOT_DIR / "build" / "symbols"
        n_syms = export_fceux_nl_from_fns(built_fns, sym_dir)
        print(f"      Symbols  : {n_syms} symbols exported to {sym_dir}")

    if args.xdelta:
        xdelta_bin = shutil.which("xdelta3")
        if not xdelta_bin:
            raise RuntimeError("xdelta3 not found in PATH.")
        patch_path = Path(args.xdelta).resolve()
        patch_path.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [xdelta_bin, "-f", "-e", "-s", str(input_path), str(output_path), str(patch_path)],
            check=True,
        )
        # Round-trip decode verification
        check_tmp = BUILD_WORK_DIR / "xdelta_check.nes"
        subprocess.run(
            [xdelta_bin, "-f", "-d", "-s", str(input_path), str(patch_path), str(check_tmp)],
            check=True,
        )
        if check_tmp.read_bytes() != rom_bytes:
            raise RuntimeError("xdelta3 round-trip decode verification failed!")
        print(
            f"      Patch    : {patch_path} ({patch_path.stat().st_size} bytes, "
            f"SHA-256: {sha256_bytes(patch_path.read_bytes())}, round-trip VERIFIED)"
        )

    if args.ips:
        ips_path = Path(args.ips).resolve()
        ips_path.parent.mkdir(parents=True, exist_ok=True)
        orig_raw = input_path.read_bytes()
        ips_bytes = _make_ips_patch(orig_raw, rom_bytes)
        if _apply_ips_patch(orig_raw, ips_bytes) != rom_bytes:
            raise RuntimeError("IPS round-trip decode verification failed!")
        ips_path.write_bytes(ips_bytes)
        print(
            f"      IPS Patch: {ips_path} ({len(ips_bytes)} bytes, "
            f"SHA-256: {sha256_bytes(ips_bytes)}, round-trip VERIFIED)"
        )

    print(f"[6/6] Build complete: {output_path}")
    print(f"      Size     : {out_info['size']} bytes (PRG={out_info['prg_size']}, CHR={out_info['chr_size']})")
    print(f"      Vectors  : NMI=${out_info['nmi']:04X}, RESET=${out_info['reset']:04X}, IRQ=${out_info['irq']:04X}")
    print(f"      SHA-256  : {out_info['sha256']}")

    if not multiplayer:
        if out_info["sha256"] != EXPECTED_INES1_SHA256:
            raise RuntimeError(
                f"Vanilla build mismatch! Expected {EXPECTED_INES1_SHA256}, got {out_info['sha256']}"
            )
        print("      Baseline : EXACT BYTE-FOR-BYTE MATCH WITH OFFICIAL SMB3 (USA) (Rev 1)!")

    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
