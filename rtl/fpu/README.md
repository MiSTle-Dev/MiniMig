# MC68881 for IcePi Zero XL

`fpga/icepi-zero-xl-fpu` builds the Zero XL core with an MC68881. The other board projects do not use this directory.
The FPU answers coprocessor ID 1 when the OSD CPU setting is a 68020; with a 68000/68010, F-line opcodes trap as before.

| File | Purpose |
|---|---|
| `m68881/` | [Kitrinx/MC68881](https://github.com/Kitrinx/MC68881) at 23f9b6a, MIT license. Changed: the NORTH constant ROM is in block RAM, and the microcode ROMs feed the datapath without an extra register, so every datapath path has two clocks (`m68881_seq.sv`, `m68881_eu.sv`, `m68881_north.sv`). Cycle timing is the same |
| `tg68k_fpu.sv` | Coprocessor dialogue, effective addresses and exceptions. Contains the FPU, runs on `clk_28m` |
| `tg68k_fpu_sync.sv` | Connects the sequencer to the CPU on `clk_sys` (four times `clk_28m`) |
| `TG68KdotC_Kernel.vhd`, `TG68K_Pack.vhd` | `rtl/tg68k` files plus the coprocessor interface and stack frame 9 |
| `TG68K.vhd` | `rtl/soc/TG68K.vhd` plus the FPU |

The last three are copies because `rtl/tg68k` is a submodule. After updating the submodule or `rtl/soc/TG68K.vhd`,
apply the same change here. `TG68K_ALU.vhd` is still used from the submodule.

While the CPU waits for the FPU it advances only on `clk_28m` edges. Data between both therefore has a full
`clk_28m` period, and the handshake flags have two `clk_sys` periods. The LPF and SDC files state these budgets.
Check them in the timing report after renaming anything in this directory.

## Simulation

```sh
make sim BOARD=icepi-zero-xl-fpu
make smoke BOARD=icepi-zero-xl-fpu
```

## Status

Built with Diamond 3.14 (81% LUT4, 93% slices) and tested on an IcePi Zero XL on 2026-12-23. AmigaOS 3.2.3 runs,
XSysInfo 0.12.0 reports a 68881 at 13.09 MHz with 0.41 MFLOPS, and AIBB 6.5 completes its BeachBall test in
31.15 seconds. No long-term stability test has been recorded.

The build does not meet timing, and neither does the Zero XL build without the FPU. The tested bitstream uses placement
seed 2: `clk_28m` reaches 28.18 of 28.6 MHz, limited by paths inside the FPU. All limits between CPU and FPU are met.
