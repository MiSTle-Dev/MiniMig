# NanoPort network card

`MINIMIG_NANOPORT` in `minimig_board.vh` adds the NanoMig network card. It is enabled in the Zero XL FPU build only.
`rtl/mistle/nanoport.v` is an unchanged copy from NanoMig, so the Amiga driver `nanoport.device` and a Companion
firmware with NanoPort support see the same card. NanoMig's `doc/NANOPORT.md` describes the registers and SPI commands.

- **AutoConfig:** Zorro II I/O board, 64 KiB, manufacturer 2011, product 78. It follows the RAM boards and Toccata,
  and precedes the control board.
- **CPU side:** the card sits on the 16-bit chip bus at `clk_28m`, like Toccata, and does not touch the 114 MHz
  TG68K paths. Reads have no side effects. The adapter in `minimig.v` passes each write once per bus cycle.
- **Interrupts:** INT2 towards the Amiga, interrupt 5 of the system controller towards the Companion.
- **Companion side:** SPI target 5. TX frames are fetched and shifted out entirely in the SPI clock domain.
- **Resources:** six EBRs for four RX and two TX slots of 2 KiB.

## Tests

`python3 bench/mistle/run.py nanoport` covers the card and the SPI receiver. The full-system test runs a small ROM that
configures the card and checks looped frames, including INT2, on a 68020 with and without Zorro III RAM and on a 68000.
It needs GNU binutils for m68k:

```sh
make -C sim smoke-nanoport BOARD=icepi-zero-xl-fpu
```
