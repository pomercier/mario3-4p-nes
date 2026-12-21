<div align="center">

# Super Mario Bros. 3 — 4 Players Simultaneous Co-op (NES)

**Four players. All 8 worlds. Stock NTSC NES hardware.**

![Release](https://img.shields.io/badge/release-v1.0.2-ffcc55?style=for-the-badge)
![NES](https://img.shields.io/badge/NTSC-NES%20MMC3-8c7af5?style=for-the-badge)
![Validation](https://img.shields.io/badge/FCEUX-64%2F64%20permutations-52b788?style=for-the-badge)
![Lag](https://img.shields.io/badge/4P%20World%201--1-0%20lag%20frames-52b788?style=for-the-badge)

[**PLAY — ONLINE ROM PATCHER**](https://pomercier.github.io/mario3-4p-nes/) · [**DOWNLOAD XDELTA & IPS**](https://github.com/pomercier/mario3-4p-nes/releases/latest) · [**BUILD FROM SOURCE**](#build-from-source)

</div>

## The whole party is invited

Play the complete **Super Mario Bros. 3** simultaneously with 1, 2, 3, or 4 players on a real NTSC Nintendo Entertainment System (standard controllers for 1–2P, **NES Four Score** required for 3–4P).

Choose **Mario, Luigi, Toad, or Princess Peach** freely on any controller. Physics and hitboxes are strictly identical across all four characters — every difference is purely visual. All eight worlds, castles, fortresses, airships, tanks, underwater stages, vertical towers, Toad Houses, bosses, and transformations (Small, Super, Fire, Raccoon, Frog, Tanooki + Jizo Statue, Hammer, P-Wing, Starman) are preserved intact.

| Character Selection | 4-Player Raccoon Flight |
| :---: | :---: |
| ![Character Select](docs/media/gameplay/character-select.png) | ![Raccoon Flying](docs/media/gameplay/raccoon-flying-right.png) |

| Features | Verified FCEUX Validation (Stock NTSC 2A03, Zero Overclock) |
| --- | --- |
| 1–4 simultaneous players &amp; unique Character Select | **64/64** ordered permutations verified in live World 1–1 gameplay |
| Authentic Mario, Luigi, Toad House Toad &amp; Ending Peach | 3-mode dynamic CHR engine (`$B0/$B1/$B2`) + dedicated 1P Solo banks |
| Strictly identical physics &amp; hitboxes across characters | **1P Solo differential parity**: bit-for-bit identical to vanilla Rev 1 (`51.5%–53.8%` CPU headroom) |
| Player-on-player head-bouncing &amp; cooperative jumps | **6/6** player pairs, A-hold high bounce, 4-hit chains, zero friendly fire |
| Cooperative horizontal &amp; tolerant vertical cameras | Zero P1 bias, outbound lock with inward/jump freedom, offscreen vertical tolerance + safe regrouping |
| Individual lives, scores, `$71` respawns &amp; 4P bottom HUD | Per-player lives/scores in NTSC-safe 4P Status Bar; World Map Reserve items apply to **all 4 players** (`8/8` verified) |
| 4-way OAM priority rotation &amp; zero OAM clobber | Exact `[16, 16, 16, 16]` OAM rotation; **0** non-player writes to `$0200-$024F` |
| Full 8-world &amp; 4P performance validation | **15/15** levels across Worlds 1–8; **0 lag frames** across 196 frames of 4P World 1–1 (`mean 24,061.6` cyc) |
| Stock NES hardware compatibility | Original **Mapper 4 MMC3** (`NES-TSROM`, 512 KB PRG + 256 KB CHR + 8 KB WRAM), NES Four Score `$10/$20` detection, `0` DPCM glitches |

---

## Required Original ROM (Strict Version & SHA-256)

**No copyrighted Nintendo ROM is distributed in this repository or its releases.**

You must supply your own unmodified copy of:

- **Title**: `Super Mario Bros. 3 (USA) (Rev 1).nes` (No-Intro **PRG1 / Rev 1** — **NOT** Rev 0 / PRG0, **NOT** Europe/Japan)
- **Size**: `393,232` bytes (`16`-byte header + `262,144` bytes PRG-ROM + `131,072` bytes CHR-ROM, Mapper 4 MMC3)

| Variant | Size (bytes) | Exact SHA-256 |
| --- | ---: | --- |
| **Original ROM — NES 2.0 header (exact `.xdelta` / `.ips` patch base)** | `393,232` | `1ddc4b429490e298c05fa70389034107c0cb50f671c7c1baaa3f228224afc2e9` |
| **Original ROM — iNES 1.0 header variant (auto-accepted by browser patcher &amp; `build.py`)** | `393,232` | `4377a7f5e6eb50bdd2ac6f249bf1a7085500aca8eb41f38545c3a2731c51a579` |
| **Headerless PRG-ROM + CHR-ROM payload (authoritative Rev 1 content)** | `393,216` | `959fdd32c71735d6fb2bd16a646d39f4ee65623273dd035e6a968e991bd13ef8` |

---

## Get the Game

### Option 1 — Online Browser Patcher (Recommended)
1. Open the [**Online ROM Patcher**](https://pomercier.github.io/mario3-4p-nes/).
2. Drop your `Super Mario Bros. 3 (USA) (Rev 1).nes` ROM (both NES 2.0 and iNES 1.0 Rev 1 headers are verified automatically).
3. Download the verified **`Super Mario Bros. 3 - 4 Players.nes`** — processed 100% locally in your browser (zero upload).

### Option 2 — Offline Patches (XDelta3 & IPS)
Both cumulative patches are published in [`patches/`](patches/) and [`docs/`](docs/) and apply directly to the **exact NES 2.0 Rev 1 base ROM** (`1ddc4b429490e298c05fa70389034107c0cb50f671c7c1baaa3f228224afc2e9`):

```sh
# Using xdelta3 (27 KB compact patch):
xdelta3 -d -s "Super Mario Bros. 3 (USA) (Rev 1).nes" \
  "patches/Super Mario Bros. 3 - 4 Players.xdelta" \
  "Super Mario Bros. 3 - 4 Players.nes"

# Or apply patches/Super Mario Bros. 3 - 4 Players.ips (591 KB) with Floating IPS (Flips) / Lunar IPS
```

| Artifact | Size (bytes) | Verified SHA-256 |
| --- | ---: | --- |
| `Super Mario Bros. 3 (USA) (Rev 1).nes` (NES 2.0 base) | `393,232` | `1ddc4b429490e298c05fa70389034107c0cb50f671c7c1baaa3f228224afc2e9` |
| `patches/Super Mario Bros. 3 - 4 Players.xdelta` | `28,043` | `93b1077a66d50fff950056968466c36fe0dda1134117dac0acfcf0701ca694f8` |
| `patches/Super Mario Bros. 3 - 4 Players.ips` | `591,052` | `ec028b9b362e8b3df9ceaa58a7a24effe49ef65abf5d544e39bfcebe39663aea` |
| `Super Mario Bros. 3 - 4 Players.nes` (output ROM) | `786,448` | `bcc940de988c1e6402c61c697a89820937a51c80884e5aeef3b2c32429ed4ec4` |

---

## Gameplay Gallery

| Title Screen (1–4P) | World 1–1 Small & 4P HUD | Statue · Tanooki · Frog · Hammer |
| :---: | :---: | :---: |
| ![Title Screen](docs/media/gameplay/title-four-players.png) | ![World 1-1](docs/media/gameplay/world-1-1-small.png) | ![Four Suits](docs/media/gameplay/four-suits-statue.png) |

| World 3–5 Underwater | World 5 Sky Tower Castle | World 8 Bowser's Castle |
| :---: | :---: | :---: |
| ![Underwater](docs/media/gameplay/underwater-frog-suits.png) | ![Castle](docs/media/gameplay/castle-w5-tower.png) | ![Bowser Castle](docs/media/gameplay/bowser-castle-4p.png) |

---

## Build from Source

Clone this repository and run **`build.py`** with your own unmodified `Super Mario Bros. 3 (USA) (Rev 1).nes` — **one single Python command**, no precompiled tools or external downloads required (`build.py` automatically compiles the bundled `nesasm` assembler from `tools/vendor/nesasm` if needed):

```sh
git clone https://github.com/pomercier/mario3-4p-nes.git
cd mario3-4p-nes

# Simple 1-command build:
python3 build.py rom_initial.nes rom_modifie.nes

# Or with default output name ("Super Mario Bros. 3 - 4 Players.nes"):
python3 build.py rom_initial.nes

# Optional: also generate verified XDelta3 and IPS patches:
python3 build.py rom_initial.nes rom_modifie.nes --xdelta out.xdelta --ips out.ips
```

All Nintendo CHR graphics are extracted deterministically from your local original ROM at build time by [`tools/builder/chr_packer.py`](tools/builder/chr_packer.py). No ROM is stored in this repository.

## NES Four Score & Controls

- **1–2 Players**: Standard NES controllers on Ports 1 &amp; 2 (Four Score optional).
- **3–4 Players**: **NES Four Score** adapter required (`$10/$20` hardware signature verified). In FCEUX, enable `Config -> Input -> Four Score`.
- **Character Select**: D-Pad moves cursor, **A** locks character, **B** cancels/frees character, **START** (any active player) launches once all active players are READY.

## Documentation

- [Architecture](docs/architecture.md) · [Memory Map](docs/memory_map.md) · [Camera System](docs/camera_system.md)
- [PvP Interactions](docs/pvp_interactions.md) · [Performance Report](docs/performance_report.md) · [NES Four Score Hardware](docs/nes_hardware_fourscore.md)
- [Checksums](SHA256SUMS.txt) · [Legal &amp; Credits](LEGAL.md)

Unofficial fan project, independent of Nintendo. No original game ROM is included.
