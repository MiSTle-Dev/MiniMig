# MC68881 for IcePi Zero XL

`fpga/icepi-zero-xl-fpu` builds the Zero XL core with an MC68881. The other board projects do not use this directory.
The FPU answers coprocessor ID 1 when the OSD CPU setting is a 68020; with a 68000/68010, F-line opcodes trap as before.

| File | Purpose |
|---|---|
| `m68881/` | [Kitrinx/MC68881](https://github.com/Kitrinx/MC68881) at 23f9b6a, unmodified, MIT license |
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
