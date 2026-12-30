#!/usr/bin/env python3
"""Repeatable regressions for the real MiSTle/IDE/configuration/ROM interfaces."""
from pathlib import Path
import argparse
import gzip
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser()
available = ['storage', 'sd_card', 'control', 'kickstart', 'sdram', 'flash', 'flash_dspi', 'flash_startup',
             'native_osd', 'nanoport', 'rtc', 'board_options']
parser.add_argument('tests', nargs='*', choices=available)
args = parser.parse_args()
tests = args.tests or available
files = {
  'flash_startup': ['rtl/soc/minimig_icepi-zero_top.sv', 'rtl/soc/minimig_virtual_top.v',
                    'rtl/mistle/flash_boot.sv', 'rtl/mistle/flash_dspi_reader.sv', 'rtl/mistle/flash_dspi.v'],
  'board_options': ['rtl/soc/minimig_icepi-zero_top.sv', 'rtl/soc/minimig_virtual_top.v',
                    'rtl/hdmi/hdmi.sv', 'rtl/rtg/rtg_video.v', 'rtl/rtg/rtg_async_fifo.v',
                    'rtl/mistle/usb_joysticks.sv', 'rtl/usb_hid_host/rtl/usb_hid_host.sv',
                    'rtl/usb_hid_host/rtl/ukp.sv', 'rtl/usb_hid_host/rtl/hid.sv',
                    'rtl/usb_hid_host/rtl/usb_hid_host_rom.v'],
  'native_osd': ['rtl/mistle/mistle_native_osd.v'],
  'nanoport': ['rtl/mistle/mcu_spi.v', 'rtl/mistle/nanoport.v'],
  'storage': ['rtl/mistle/sdc_controller.sv', 'rtl/minimig/ide.v', 'rtl/minimig/ide_fifo.v'],
  'sd_card': ['rtl/mistle/mcu_spi.v', 'rtl/mistle/sd_card.v', 'rtl/mistle/sd_rw.v',
              'rtl/mistle/sdcmd_ctrl.v', 'sim/ebr_models.sv'],
  'control': ['rtl/mistle/mcu_spi.v', 'rtl/mistle/sysctrl.v', 'rtl/mistle/mistle_osd.sv', 'rtl/minimig/userio_config.v'],
  'rtc': ['rtl/mistle/sysctrl.v', 'rtl/mistle/minimig_rtc.v'],
  'kickstart': ['rtl/mistle/kickstart_loader.sv'],
  'sdram': ['sim/sdr_chip_model.v'],
  'flash': ['rtl/mistle/flash_boot.sv'],
  'flash_dspi': ['rtl/mistle/flash_boot.sv', 'rtl/mistle/flash_dspi_reader.sv', 'rtl/mistle/flash_dspi.v'],
}
with tempfile.TemporaryDirectory(prefix='minimig-mistle-tests-') as work:
  if 'control' in tests:
    # Feed the SPI test the freshly generated ROM, including the version seen by Companion.
    generator = [sys.executable, str(ROOT / 'tools/build_menu.py')]
    expected = subprocess.check_output([*generator, '--print-version'], text=True).strip()
    for version, options in [('0.1.0-test', ['--version', '0.1.0-test']), (expected, [])]:
      subprocess.run([*generator, '--output', work, *options], check=True)
      rom = bytes.fromhex((Path(work) / 'amiga_xml.hex').read_text())
      menu = ET.fromstring(gzip.decompress(rom))
      if len(rom) != 2048 or menu.get('version') != version or version in ('', 'unset'):
        raise RuntimeError(f'Invalid Companion ROM or version, expected {version!r}')
      defaults = {'T': '3', 'C': '3', 'Y': '3', 'X': '1', 'Q': '3', 'Z': '0', 'O': '0', 'I': '1'}
      for setting, value in defaults.items():
        entry = menu.find(f".//list[@id='{setting}']")
        if entry is None or entry.get('default') != value:
          raise RuntimeError(f'Expected Companion menu default {setting}={value}')
  for name in tests:
    boards = ['icepi-zero', 'icepi-zero-xl'] if name in ('flash_startup', 'board_options') else ['icepi-zero']
    for board in boards:
      binary = Path(work) / name
      board_dir = ROOT / 'fpga' / board
      options = []
      if name in ('flash_startup', 'board_options'):
        options = ['-i', '-I', str(board_dir), '-I', str(ROOT / 'rtl/soc')]
      if name == 'board_options':
        options.append(f'-Pboard_options_tb.XL={int(board == "icepi-zero-xl")}')
      if name == 'control':
        options = ['-I', work]
      subprocess.run(['iverilog', '-g2012', '-DENABLE_RTC', *options, '-I', str(ROOT / 'config'),
              '-s', name + '_tb', '-o', str(binary), str(ROOT / f'bench/mistle/{name}_tb.sv'),
              *(str(ROOT / f) for f in files[name])], check=True)
      run_dir = {'board_options': board_dir, 'control': work}.get(name, ROOT / 'config')
      if name == 'control':
        for half in (50, 25):
          subprocess.run(['vvp', str(binary), f'+half={half}'], cwd=run_dir, check=True)
      else:
        subprocess.run(['vvp', str(binary)], cwd=run_dir, check=True)
# vim: ts=2 sw=2 tw=120 et
