# MiniMig MiSTle for IcePi Zero and IcePi Zero XL

A standalone merge of the current `icepi-zero-minimig` Amiga core with NanoMig's MiSTle FPGA Companion framework.
Only IcePi Zero (LFE5U-25F) and IcePi Zero XL (LFE5U-45F) are included.

The stable TG68K, chipset, Amber, SDRAM/cache, RTG, C2P and HDMI/audio paths are retained. The board top is SystemVerilog.
EightThirtyTwo, cfide, controller firmware, VGA/dithering, jcapture/JTAG debug, I2S and drive-sound outputs are removed.
Both boards support [Picasso96 RTG](#rtg-video-picasso96) at 1024×768 and 1280×720. Zero XL also adds
[a Paula low-pass filter and Toccata playback](#hdmi-audio). Local USB is joystick-only.

## Build

Install Lattice Diamond 3.14, `diamondc`, `grc`, and Python 3. Initialize the TG68K, USB host and Toccata submodules before building.

```sh
git submodule update --init --recursive
make zero
make xl
make xl-fpu
```

`make xl-fpu` builds the Zero XL core with an [MC68881 FPU](rtl/fpu/README.md) for the 68020 CPU settings.
It also contains the [NanoPort network card](doc/NANOPORT.md).

Each build generates its compressed Companion menu from `config/amiga.xml`, then builds its own board project.
Builds do not program the board. Bitstreams, resource reports and timing reports are in each board's
`Minimig_IcePi-Zero*` implementation directory. A generated bitstream alone does not establish timing closure.

The Companion menu embeds the core version from `git describe --tags --always --dirty`. Companion firmware
with string version support shows it under **About → Core**. Outside Git the generator uses the SVN revision
if available, otherwise `unknown`. Run `python3 tools/build_menu.py --print-version` to preview it.

To package both boards and the [RTG driver disk](#build-the-rtg-driver), run `./build.sh`. Use
`./build.sh --version 0.1.0` to set the same version in both menus and bitstream filenames. Each board script
also accepts `--version` as its first option. With `--copy-only`, the version only labels the files in `dist/`.
Companion firmware is versioned separately.

## FPGA Companion and media

### Companion setup and wiring

Both boards use NanoMig's [IcePi Carrier](https://github.com/MiSTle-Dev/Boards/tree/main/icepi_carrier) interface.
Use a carrier with its support MCU, or wire a supported standalone Companion such as a Raspberry Pi Pico/RP2040.
Install [FPGA Companion firmware](https://github.com/MiSTle-Dev/FPGA-Companion) built for the actual MCU/carrier;
see its [RP2040 setup guide](https://github.com/MiSTle-Dev/FPGA-Companion/tree/main/src/rp2040) for firmware and pinouts.
For a Pico, hold BOOTSEL while connecting USB and copy the matching `fpga_companion.uf2` onto the bootloader drive.
Program the FPGA separately with the bitstream for **Zero or Zero XL**, respectively.

Connect the USB keyboard, mouse and USB joysticks to Companion's USB host interface. Companion manages the OSD,
configuration and filesystem sector translation; the FPGA performs the native SD transfers and Amiga image/IDE work.
The MCU and its connection must work for SD-backed images to be usable, even when Kickstart boots from SPI flash.

GPIO17 selects the SPI wiring: leave it unconnected (internal pull-down) or drive it low for standard wiring;
drive it high at 3.3 V for alternate wiring. Set the selector before SPI communication starts and keep it fixed
during operation. The mappings below apply to both Zero and Zero XL; parentheses give physical header pin numbers.
Alternate wiring follows the standard Raspberry Pi GPIO header SPI0 pinout: CE0 on GPIO8, SCLK on GPIO11,
MOSI on GPIO10 and MISO on GPIO9.

| Signal | Standard wiring | Alternate wiring | Direction relative to FPGA |
| --- | --- | --- | --- |
| SPI chip select, active low | GPIO18 (12) | GPIO8 (24) | Input |
| SPI clock (SCK) | GPIO24 (18) | GPIO11 (23) | Input |
| Companion-to-FPGA data (MOSI) | GPIO25 (22) | GPIO10 (19) | Input |
| FPGA-to-Companion data (MISO) | GPIO21 (40) | GPIO9 (21) | Output |
| Companion interrupt, active low | GPIO22 (15) | GPIO22 (15) | Output |
| Wiring selector | GPIO17 (11): low | GPIO17 (11): high | Input |

The unused MISO pin is high impedance: GPIO9 in standard mode, GPIO21 in alternate mode.

SPI uses MODE1. For a hand-wired setup, NanoMig's IcePi guide specifies a **220-ohm series resistor on SCK**.
Use the carrier schematic or Companion pinout for the MCU end of each connection and connect a common ground.
Standard wiring retains both physical joystick ports on GPIO0–11. Alternate wiring reuses GPIO8–11 for SPI and
disables those physical inputs on the second joystick port; GPIO6 and GPIO7 remain available, and Companion joystick
input still works. The first physical joystick port on GPIO0–5 is unchanged.
The native four-bit SD interface is CMD=N16, CLK=P15,
DAT0=P14, DAT1=R14, DAT2=M15 and DAT3=M14. Both FPGA variants use this interface.

### SD card, images and OSD

Prepare a FAT32 SD card with your Amiga media. The embedded menu uses these defaults; files can also be selected
through the OSD:

| Media | Slot | Default filename |
| --- | --- | --- |
| Floppy DF0–DF3 | 0–3 | `df0.adf`–`df3.adf` |
| Hard disk DH0–DH1 | 4–5 | `dh0.hdf`, `dh1.hdf` |
| Kickstart upload | ROM image 0 | `kick.rom` |

Start with `df0.adf` and a Kickstart image. Open the Companion menu with its default **F12** hotkey;
**Shift+F12** opens the Companion system menu and **Esc** goes back/closes the menu.
The hotkey can be changed in Companion firmware configuration. Save/reload uses `amiga.ini`.
The FPGA supplies the menu from `config/amiga.xml`, using the existing Companion XML control types.
Its compressed payload has a dedicated 2048-byte EBR; changes are generated with `make menu` and included in FPGA builds.

**Storage → IDE** defaults to enabled. If a saved configuration disables IDE, enable it and save the setting.
The core searches **sectors 0–15** of a whole-disk HDF for the first `RDSK` header. Like NanoMig, it uses the low
16 bits of the cylinder count, 5 bits of the head count and 8 bits of the sectors per track. Unusual geometry
does not prevent detection, though software using CHS still needs usable geometry. Guest sector 0 always maps
to the start of the image. HDF files can range from 512 bytes to 128 GiB. The core exposes only complete
512-byte sectors and ignores any trailing bytes.
CD-ROM, raw-card/partition mounting and synthetic RDB creation are unsupported.

ATA multiple mode defaults to 16 sectors per block (8 KiB) after reset or image insertion. IDENTIFY reports
a maximum of 32 sectors (16 KiB) in word 47 and the current setting in word 59. The guest can select
1, 2, 4, 8, 16 or 32 sectors per block or disable multiple mode separately for each drive.

### Kickstart and core settings

Select a 256 KiB or 512 KiB Kickstart ROM through Companion. A 256 KiB ROM is mirrored in the 512 KiB SDRAM window.
At power-on the NanoMig DSPI reader can instead copy a 512 KiB ROM from flash byte offset `0x400000`.
For a 256 KiB ROM, program the same file at `0x400000` and `0x440000`, as in NanoMig.
`USRMCLK` uses the unshifted 28 MHz clock. The DSPI reader launches command/address data and chip select on
falling edges and samples returned data on rising edges. Its `mspi_clk_ts` input remains on D12 with a pull-down
(0 drives the clock). A request/acknowledge bridge connects the reader to the 114 MHz SDRAM boot sequencer. Companion ROM upload overrides the startup flash copy.
The Amiga stays reset until the selected ROM copy is acknowledged by SDRAM.
Companion and its OSD remain available while the Amiga is reset.
The earlier 114 MHz flash implementation failed the first hardware test. The 28 MHz revision passes pin-level
simulation and has been confirmed working on hardware.

The default configuration uses a 68020, AGA, 2 MiB chip RAM, 512 KiB slow RAM and `Maximum` fast RAM.
Turbo and overclock default to off. Saved settings override these defaults.
The menu also offers 68000, 68010 and 68EC020. Overclock is effective only with both turbo settings enabled.
Fast RAM retains the stable core's `Maximum` autoconfiguration behavior. See [configuration mappings](doc/CONFIGURATION.md).

The local USB joystick host defaults to on for Zero XL and off for Zero. Override the board-top
`USB_JOYSTICKS` parameter to change this. One 60 MHz host handles both ports. Companion handles keyboard and mouse input.
Joystick input sources merge before the swap setting is applied.

## HDMI audio

IcePi Zero sends unfiltered Paula audio to HDMI. **Zero XL** adds two features.

- **Paula low-pass filter.** Amiga software controls the filter through the power LED signal. The filter
  is active when the LED is on and bypassed when it is off. It affects Paula audio only.
- **Toccata sound card.** AmigaOS detects the [Toccata](rtl/fpga-toccata/readme.md) through Zorro II
  AutoConfig. Use a Toccata-compatible driver, such as the Toccata driver for AHI, for 8-bit or 16-bit
  mono or stereo playback. The core mixes Toccata and Paula into the same HDMI output. Recording is unsupported.

On both boards, **F12 → Settings → Volume** controls the HDMI output. Set **Stereo Mix** to **Disabled**
to keep the left and right channels separate. The default **Enabled** setting sends their average to both channels.

## RTG video (Picasso96)

Both boards use the same `minimig.card` **1.17** driver. Each board’s bitstream supports both HDMI profiles. The Amiga boots
in native video and switches to RTG when Picasso96 opens an RTG screen. The Companion OSD works in either mode.

In **F12 → System**, select **68020** for **CPU** and **Maximum** for **Fastmem** to leave room for AmigaOS
and the framebuffer. The driver requests 4 MiB of Fast RAM by default and reduces the reservation if allocation
fails. The optional `VIDEOMEMORY=<n>` monitor tooltype accepts 1–7 MiB.

### Build the RTG driver

Run from the repository root:

```sh
make -C amiga_sw/rtg
```

Requirements are GNU make 4.3+, bash, curl, 7z, Python 3, `xdftool` from amitools, and an installed
`vasmm68k_mot` assembler (default `~/vbcc/bin/vasmm68k_mot`). Set `VBCC=/path/to/vbcc` for another installation.
Missing Amiga NDK and P96 headers are downloaded into `amiga_sw/rtg/.deps` and reused; the assembler is not downloaded.

The build produces `minimig.card`, its assembler listing, the read-only `rtgcheck` diagnostic, and
`minimig-rtg.adf`, an 880 KiB OFS transfer disk named `MinimigRTG`. Both profiles use this driver and ADF.
Serial logging is disabled by default and can be enabled with `DEBUG=1`.

### Install and select an RTG screen

1. Install Picasso96 on the Amiga; P96 2.0 is supported. If a board choice is required, select **PicassoIV** to
   obtain a monitor executable.
2. Mount `amiga_sw/rtg/minimig-rtg.adf` and copy the driver from an Amiga Shell:

   ```text
   Copy MinimigRTG:Libs/Picasso96/minimig.card LIBS:Picasso96/minimig.card
   ```

3. Rename `DEVS:Monitors/PicassoIV` and `PicassoIV.info` to `Minimig` and `Minimig.info`.
4. In Workbench, select the **Minimig** monitor icon, open **Information** and replace the existing
   `BOARDTYPE` entry with `BOARDTYPE=minimig`. Choose a profile below, save the icon and reboot.

### Choose an HDMI profile

The driver reads the monitor tooltypes at startup. One profile applies to every RTG screen, including games
and Workbench. Both profiles use a 66 MHz pixel clock. Check that your display accepts the selected refresh rate.

| HDMI output | Refresh rate | Monitor tooltypes, one per line | Full-screen source sizes |
| --- | --- | --- | --- |
| 1024×768 (default) | 60.93 Hz | `BOARDTYPE=minimig` | 1024×768 or 512×384 |
| 1280×720 | 53.33 Hz | `BOARDTYPE=minimig`<br>`RTG720P` | 1280×720 or 640×360 |

For example, to use 720p and request 4 MiB of video memory, enter these three tooltypes on separate lines.

```text
BOARDTYPE=minimig
RTG720P
VIDEOMEMORY=4
```

`RTG720P` is a standalone flag. Remove it to return to 1024×768. After changing profiles, save the icon,
reboot and retest your modes. The driver selects the raster through bit 1 of `$B80110`.

### Create modes in Picasso96Mode

1. Open **Picasso96Mode** and attach a setting to the **Minimig** board. The transfer ADF supplies the
   driver and diagnostic. Create the mode list yourself.
2. Enter the source resolution. For a full-screen desktop with larger text, start with **512×384** on the
   default profile or **640×360** on the 720p profile. The driver doubles each pixel in both directions.
3. Create a mode for each color format you need. Choose 8-bit CLUT for indexed color or 15-bit RGB555
   or 16-bit RGB565 for direct color. Direct color uses twice as much framebuffer memory as CLUT.
4. Test each mode and check that the pointer and desktop edges are visible. Save the working modes, then
   select a Workbench mode in **Prefs:ScreenMode**.

If the board is missing, check `BOARDTYPE` and the installed driver path. Run `MinimigRTG:rtgcheck` from the
mounted ADF to inspect the RTG ID, status, available Fast RAM and driver detection without switching video.

### How custom modes fit the screen

The driver accepts sizes from 16×16 up to the selected profile's dimensions. It tries 3×, 2× and 1× in
that order, using the largest factor that fits both dimensions. The table shows the visible image after
cropping and scaling. Black borders fill the remaining area.

| Source in Picasso96Mode | Default 1024×768 | With `RTG720P` 1280×720 |
| --- | --- | --- |
| 320×200 | 3× → 960×576 | 3× → 960×576 |
| 320×240 | 3× → 960×720 | 3× → 960×720 |
| 320×256 | 3× → 960×768 | 2× → 640×512 |
| 512×384 | 2× → **1024×768** | 1× → 512×384 |
| 640×360 | 1× → 640×352 | 2× → **1280×720** |
| 640×480 | 1× → 640×480 | 1× → 640×480 |
| 800×600 | 1× → 800×592 | 1× → 800×592 |
| 1024×768 | 1× → **1024×768** | Too tall |
| 1280×720 | Too wide | 1× → **1280×720** |

To keep the entire desktop visible, choose a width divisible by 16 and a height divisible by 16
(8 is sufficient at 2×). The driver trims partial blocks from the right and bottom while preserving
the bitmap stride. It centers the image in 16-pixel steps, placing any extra block on the right or bottom.

### RTG limitations

- Out-of-range sizes disable RTG scanout. Mode clock settings do not reprogram the physical HDMI timing.
- Horizontal panning is unsupported. Dragged screens must share pixel format and repetition settings.
  Split positions have single-output-line precision. The driver disables splits too close to either edge
  to prefill the RTG FIFOs.
- Rendering uses the CPU. The driver provides no hardware blitter or sprite acceleration. Applications
  control double buffering through P96. Vertical repetition rereads rows from SDRAM.

See the [driver README](amiga_sw/rtg/README) for detailed behavior and version history.

## Tests and simulation

```sh
make test
make smoke
make -C sim run ROM=/path/to/kick.rom ARGS="--df0 /path/to/workbench.adf --seconds 10 --window"
```

`make test` requires Icarus Verilog and runs the retained production IDE regression plus the new storage,
configuration/SPI/OSD, Kickstart, SDRAM-model, flash-sequencer, pin-level DSPI and mouse/keyboard input tests.
The testbench files remain under `bench/mistle` for future regressions.

The simulator requires GHDL, Verilator, a C++ compiler and SDL2 development files. It migrates NanoMig's native SD and
Companion image model to the real stable TG68K, chipset and SDRAM path. It supports headless execution, an optional
window, FST traces and PPM screenshots. Disk images are read-only by default. See [simulation](sim/README.md).

Run `python3 bench/cpu_cache_fsm/run.py` and `python3 bench/rtg_hdmi/run.py` for focused cache and video checks.
Run `make -C amiga_sw/rtg test` to exercise both driver profiles and TG68K transfers. Physical USB, Companion wiring and FPGA timing require hardware
validation; simulation does not model FPGA routing or HDMI electrical signaling.

See [source provenance](doc/PROVENANCE.md) and [validation results](doc/VALIDATION.md).

## Credits

Dennis van Weeren created the original MiniMig.

The IcePi MiniMig project credits its code to the respective authors, copyright © 2005–2026.
Existing copyright and license notices are preserved in the source files. See [LICENSE](LICENSE) and
[source provenance](doc/PROVENANCE.md) for licensing and component origins.
