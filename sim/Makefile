PYTHON ?= python3
JOBS ?= 4
BOARD ?= icepi-zero
ROM ?=
ARGS ?=

.PHONY: all run smoke smoke-rtg smoke-nanoport
all:
	$(PYTHON) build.py -j $(JOBS) --board $(BOARD)

run: all
	./build/minimig-sim --rom "$(ROM)" $(ARGS)

smoke: all
	$(PYTHON) smoke_rom.py build/smoke.rom
	./build/minimig-sim --rom build/smoke.rom --smoke --seconds 0.2

smoke-rtg: all
	$(PYTHON) smoke_rom.py build/smoke-rtg.rom --rtg-registers
	./build/minimig-sim --rom build/smoke-rtg.rom --smoke --seconds 0.2

# Needs BOARD=icepi-zero-xl-fpu and GNU binutils for m68k. Covers 68020 with
# Zorro III, 68020 without fast RAM and 68000.
smoke-nanoport: all
	m68k-linux-gnu-as -m68000 -o build/nanoport.o nanoport_test.s
	m68k-linux-gnu-ld -Ttext=0xf80000 -o build/nanoport.elf build/nanoport.o
	m68k-linux-gnu-objcopy -O binary -j .text --pad-to=0x1000000 --gap-fill=0xff build/nanoport.elf build/nanoport.rom
	CPU=3 MEMORY=0x37 ./build/minimig-sim --rom build/nanoport.rom --smoke --seconds 0.4
	CPU=15 MEMORY=0x37 ./build/minimig-sim --rom build/nanoport.rom --smoke --seconds 0.4
	CPU=3 MEMORY=0x07 ./build/minimig-sim --rom build/nanoport.rom --smoke --seconds 0.4
	CPU=0 MEMORY=0x37 ./build/minimig-sim --rom build/nanoport.rom --smoke --seconds 0.6
