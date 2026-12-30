# MiSTle integration regressions

Run `python3 bench/mistle/run.py` from the project root. Individual cases can be selected:

```sh
python3 bench/mistle/run.py storage
python3 bench/mistle/run.py control kickstart
```

- `board_options_tb.sv` checks both board defaults, USB ROM loading and joystick mapping, reset, HDMI audio saturation
  and RTG raster selection through the board and virtual tops. It injects decoded button states and PCM samples.
- `storage_tb.sv` connects the extracted/adapted sector controller to the production stable IDE and FIFO RTL. It checks
  RDB discovery in sectors 0–15, short images, probing during Amiga reset, restart on replacement and LBA mapping.
  It also checks both drive geometries, exact capacity, last-sector access, bounds rejection, CHS increment,
  16-sector default and 32-sector multiple reads and writes, DRQ boundaries, FIFO wraparound, partial final blocks,
  per-drive mode changes, payload byte order,
  floppy/HDD ownership, media replacement/ejection,
  command-generation cancellation, reset recovery, zero-count 256-sector reads, and native write errors. It races
  Paula-style reads and writes against IDE grants and checks guest drive/head and status after warm reset.
- `sd_card_tb.sv` sends Companion SPI commands through the production receiver and SD wrapper. It tests short busy
  polls, late translation replies, direct mapping and cancellation, with native busy and done driven by the bench.
- `control_tb.sv` sends real MODE1 Companion SPI transactions and checks CPU/RAM encodings, reset latching, overclock
  gating, chipset settings, u8g2 tile writes and OSD guest-input suppression. It reads the full menu at 10 and 20 MHz
  with a 28.57 MHz local clock and 100 ns of extra delay between bytes.
- `nanoport_tb.sv` passes frames in both directions between the CPU port of the network card and back-to-back
  Companion SPI transactions, and checks status words, interrupts, a full RX ring and ring reset.
- `rtc_tb.sv` sends the Companion's time command through the system controller and checks the clock registers over
  minute, hour, day, month, year and leap year changes.
- `kickstart_tb.sv` transfers complete 256/512 KiB streams across unrelated clocks, checks every SDRAM host write and
  address, 256 KiB mirroring, delayed acknowledgements, invalid selection and interrupted-upload timeout/retry.

- `sdram_tb.sv` checks CASDELAY=2 bank interleaving, sequential bursts, interruption, pipelined reads and byte masks.
- `flash_startup_tb.sv` exercises both board profiles, including SDRAM readiness, restart, the registered ROM port,
  pending Companion writes during flash takeover and multi-cycle acknowledgements.
- `flash_tb.sv` checks flash word addressing, paired 16-bit data, SDRAM host acknowledgements and Companion takeover.
- `flash_dspi_tb.sv` connects that sequencer to the real DSPI reader/clock bridge and a pin-level flash model.
  It checks BBh command/address/mode cycles, continuous reads, data delayed after falling edges, payload byte order,
  two host clock rates/phases, reset in continuous mode and during a read, plus abort during SPI and host writes.

The SD transport in the storage bench is a byte-accurate transactional model. Native SD command/data/CRC behavior and
Companion ROM FIFO integration are exercised by the migrated simulator instead. Physical timing remains a board check.
All temporary test products are created outside the source tree.
