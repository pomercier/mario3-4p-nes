# NES Hardware, Four Score & PPU Constraints

## Hardware Compliance
| Subsystem | Requirement | Implementation |
|---|---|---|
| CPU | Ricoh 2A03 / 6502 (NTSC 1.789773 MHz, 29,780.5 cyc/frame) | Zero overclock; 0 lag frames in 4P World 1-1 |
| Mapper | Original Mapper 4 MMC3 (`NES-TSROM`, 8 KB WRAM) | Preserved intact; scanline IRQ loops stay page-aligned (`$9E47`/`$9E66`) |
| PPU | 64 OAM sprites, 8 sprites/scanline, 4 sprite palettes | 4P sprites confined to `$00..$4F`, enemies shifted to `$50..$FC`; 4-phase OAM rotation gives exact `[16,16,16,16]` fairness |
| Palettes | Zero enemy/BG palette corruption | Inspects area palettes 1..3 dynamically (`MP_PalOutlineAt1`), uses Palette 0 for Peach pink while aligning Bros/Toad to existing area sprite palettes |
| Runtime | Zero Lua/emulator dependencies | Standalone `.nes` ROM; Lua used strictly for automated FCEUX tests |

## NES Four Score Driver (`src/hardware/controllers.asm`)
- **24-Bit Serial Read**: Strobes `$4016` and reads unrolled bytes for Port 1 (`P1, P3, Sig1`) and Port 2 (`P2, P4, Sig2`).
- **Authentic Hardware Signatures**: Recognizes Four Score ONLY when `Sig1 == $10` AND `Sig2 == $20`. Without Four Score, P3 & P4 inputs are forced to `$00` and selecting 3P/4P on the Title Screen is blocked with audio feedback (`MP_MenuNeedFSWarn`).
- **DPCM Safety**: Performs full double-read comparison (`Pass A` vs `Pass B`, up to 4 retries) to neutralize APU DMC DMA bit-deletion glitches (`MP_DPCM_GlitchCnt == 0` verified across all tests).
- **Opposite D-Pad Sanitization**: Applies SMB3's original `Read_Joypads_UnkTable` to all 4 controllers independently, preventing illegal Left+Right or Up+Down inputs.
- **1P/2P Fast Path**: Works natively on standard 2-controller NES consoles without a Four Score attached.
