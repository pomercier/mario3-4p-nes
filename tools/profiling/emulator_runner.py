#!/usr/bin/env python3
"""
Deterministic headless FCEUX NES emulator runner with strict timeout and process-group cleanup.

FCEUX is the sole authorized emulator for all functional, Lua, regression, CPU profiling,
OAM/PPU inspection, Four Score, stress, and campaign validation in this project.
"""

from __future__ import annotations

import json
import os
import signal
import subprocess
import tempfile
import time
from pathlib import Path
from typing import Any

ROOT_DIR = Path(__file__).resolve().parents[2]


def _kill_process_group(proc: subprocess.Popen[Any]) -> None:
    if proc.poll() is not None:
        return
    try:
        pgid = os.getpgid(proc.pid)
        os.killpg(pgid, signal.SIGTERM)
        try:
            proc.wait(timeout=2.0)
        except subprocess.TimeoutExpired:
            os.killpg(pgid, signal.SIGKILL)
            proc.wait(timeout=2.0)
    except ProcessLookupError:
        pass
    except Exception:
        try:
            proc.kill()
        except Exception:
            pass


def run_fceux(
    rom_path: Path | str,
    lua_script: Path | str,
    *,
    fourscore: bool = False,
    pal: bool = False,
    newppu: bool = False,
    timeout_s: float = 30.0,
    env_extra: dict[str, str] | None = None,
) -> dict[str, Any]:
    """Run FCEUX headlessly under xvfb-run with strict process-group cleanup."""
    rom_path = Path(rom_path).resolve()
    lua_script = Path(lua_script).resolve()
    if not rom_path.is_file():
        raise FileNotFoundError(f"ROM not found: {rom_path}")
    if not lua_script.is_file():
        raise FileNotFoundError(f"Lua script not found: {lua_script}")

    cmd = [
        "xvfb-run",
        "-a",
        "fceux",
        "--sound",
        "0",
        "--fourscore",
        "1" if fourscore else "0",
        "--pal",
        "1" if pal else "0",
        "--newppu",
        "1" if newppu else "0",
        "--loadlua",
        str(lua_script),
        str(rom_path),
    ]

    env = os.environ.copy()
    env["SDL_AUDIODRIVER"] = "dummy"
    env["QT_QPA_PLATFORM"] = "xcb"
    env["LC_ALL"] = "C.UTF-8"
    if env_extra:
        env.update(env_extra)

    t0 = time.monotonic()
    proc = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        env=env,
        start_new_session=True,
    )
    timed_out = False
    try:
        stdout, stderr = proc.communicate(timeout=timeout_s)
    except subprocess.TimeoutExpired:
        timed_out = True
        _kill_process_group(proc)
        stdout, stderr = proc.communicate()
    finally:
        _kill_process_group(proc)

    elapsed = time.monotonic() - t0
    return {
        "emulator": "fceux",
        "returncode": proc.returncode,
        "timed_out": timed_out,
        "elapsed_s": round(elapsed, 3),
        "stdout": stdout,
        "stderr": stderr,
    }


def load_symbols(sym_dir: Path | None = None) -> dict[str, int]:
    """Load symbol table exported by build.py --symbols."""
    if sym_dir is None:
        sym_dir = ROOT_DIR / "build" / "symbols"
    sym_file = sym_dir / "symbols.json"
    if not sym_file.is_file():
        return {}
    return json.loads(sym_file.read_text())


def run_fceux_json(
    rom_path: Path | str,
    lua_script: Path | str,
    *,
    fourscore: bool = False,
    pal: bool = False,
    newppu: bool = False,
    timeout_s: float = 30.0,
    config: dict[str, Any] | None = None,
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Run an FCEUX Lua script that reads M3_CONFIG_PATH / M3_CFG_* and writes M3_RESULT_PATH as JSON."""
    with tempfile.TemporaryDirectory(prefix="m3_4p_test_") as tmp:
        tmp_dir = Path(tmp)
        cfg_path = tmp_dir / "config.json"
        out_path = tmp_dir / "result.json"
        if config is not None:
            cfg_path.write_text(json.dumps(config))
        env_extra = {
            "M3_CONFIG_PATH": str(cfg_path),
            "M3_RESULT_PATH": str(out_path),
        }
        if config:
            for k, v in config.items():
                env_extra[f"M3_CFG_{k.upper()}"] = str(v)

        run_info = run_fceux(
            rom_path,
            lua_script,
            fourscore=fourscore,
            pal=pal,
            newppu=newppu,
            timeout_s=timeout_s,
            env_extra=env_extra,
        )
        result: dict[str, Any] = {}
        if out_path.is_file():
            raw = out_path.read_text().strip()
            if raw:
                try:
                    result = json.loads(raw)
                except json.JSONDecodeError:
                    result = {"raw": raw}
        return run_info, result
