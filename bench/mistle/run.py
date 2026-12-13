#!/usr/bin/env python3
"""Repeatable regressions for the real MiSTle/IDE/configuration/ROM interfaces."""
from pathlib import Path
import argparse
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser()
parser.add_argument('tests', nargs='*',
    choices=['storage', 'control', 'kickstart', 'sdram', 'flash', 'flash_dspi', 'flash_startup', 'native_osd', 'board_options'])
args = parser.parse_args()
tests = args.tests or ['storage', 'control', 'kickstart', 'sdram', 'flash', 'flash_dspi', 'flash_startup', 'native_osd', 'board_options']
files = {
  'flash_startup': ['rtl/soc/minimig_icepi-zero_top.sv', 'rtl/soc/minimig_virtual_top.v',
                    'rtl/mistle/flash_boot.sv', 'rtl/mistle/flash_dspi_reader.sv', 'rtl/mistle/flash_dspi.v'],
  'board_options': ['rtl/soc/minimig_icepi-zero_top.sv', 'rtl/soc/minimig_virtual_top.v',
                    'rtl/hdmi/hdmi.sv', 'rtl/rtg/rtg_video.v', 'rtl/rtg/rtg_async_fifo.v',
                    'rtl/mistle/usb_joysticks.sv', 'rtl/usb_hid_host/rtl/usb_hid_host.sv',
                    'rtl/usb_hid_host/rtl/ukp.sv', 'rtl/usb_hid_host/rtl/hid.sv',
                    'rtl/usb_hid_host/rtl/usb_hid_host_rom.v'],
  'native_osd': ['rtl/mistle/mistle_native_osd.v'],
  'storage': ['rtl/mistle/sdc_controller.sv', 'rtl/minimig/ide.v', 'rtl/minimig/ide_fifo.v'],
  'control': ['rtl/mistle/mcu_spi.v', 'rtl/mistle/sysctrl.v', 'rtl/mistle/mistle_osd.sv', 'rtl/minimig/userio_config.v'],
  'kickstart': ['rtl/mistle/kickstart_loader.sv'],
  'sdram': ['sim/sdr_chip_model.v'],
  'flash': ['rtl/mistle/flash_boot.sv'],
  'flash_dspi': ['rtl/mistle/flash_boot.sv', 'rtl/mistle/flash_dspi_reader.sv', 'rtl/mistle/flash_dspi.v'],
}
with tempfile.TemporaryDirectory(prefix='minimig-mistle-tests-') as work:
  for name in tests:
    boards = ['icepi-zero', 'icepi-zero-xl'] if name == 'board_options' else ['icepi-zero']
    for board in boards:
      binary = Path(work) / name
      board_dir = ROOT / 'fpga' / board
      options = []
      if name in ('flash_startup', 'board_options'):
        options = ['-i', '-I', str(board_dir), '-I', str(ROOT / 'rtl/soc')]
      if name == 'board_options':
        options.append(f'-Pboard_options_tb.XL={int(board == "icepi-zero-xl")}')
      subprocess.run(['iverilog', '-g2012', '-DENABLE_RTC', *options, '-I', str(ROOT / 'config'),
              '-s', name + '_tb', '-o', str(binary), str(ROOT / f'bench/mistle/{name}_tb.sv'),
              *(str(ROOT / f) for f in files[name])], check=True)
      subprocess.run(['vvp', str(binary)], cwd=board_dir if name == 'board_options' else ROOT / 'config', check=True)
# vim: ts=2 sw=2 tw=120 et
