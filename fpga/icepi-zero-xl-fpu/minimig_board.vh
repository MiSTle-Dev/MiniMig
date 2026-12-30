`define LATTICE

`define MINIMIG_VIRTUAL
`define MINIMIG_STATIC_HDMI_TIMING
`define MINIMIG_USB
`define MINIMIG_USB_JOYSTICKS
`define MINIMIG_PAULA_AUDIO_FILTER
`define MINIMIG_TOCCATA_HDMI

// Four posted CPU writes with byte merging and same-row extended drains.
`define MINIMIG_SDRAM_WRITE_QUEUE

// Use combinational ECP5 DSPs for the blitter barrel shifters.
`define MINIMIG_ECP5_BLITTER_DSP

`define ENABLE_RTC

// MC68881 coprocessor for the 68020 settings, see rtl/fpu/README.md.
`define MINIMIG_FPU

// SANA-II network card served by the FPGA Companion, see doc/NANOPORT.md.
`define MINIMIG_NANOPORT
