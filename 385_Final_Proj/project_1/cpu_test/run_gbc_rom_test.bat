@echo off
setlocal
set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "SCRIPT_DIR=%~dp0"
set "PROJ_DIR=%SCRIPT_DIR%.."
set "CPU_DIR=%PROJ_DIR%\..\..\385_Final_CPU\T80"
set "SRC_DIR=%PROJ_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJ_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJ_DIR%\project_1.sim\gbc_rom_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
mkdir "%WORK_DIR%"
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvhdl.bat" ^
  "%CPU_DIR%\T80_Pack.vhd" ^
  "%CPU_DIR%\T80_ALU.vhd" ^
  "%CPU_DIR%\T80_MCode.vhd" ^
  "%CPU_DIR%\T80_Reg.vhd" ^
  "%CPU_DIR%\T80.vhd" ^
  "%CPU_DIR%\GBse.vhd"
if errorlevel 1 goto :fail

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%SCRIPT_DIR%cpu_bram_models.sv" ^
  "%SRC_DIR%\sm83_wrapper.sv" ^
  "%SRC_DIR%\gb_clock_gen.sv" ^
  "%SRC_DIR%\gb_boot_stub.sv" ^
  "%SRC_DIR%\gb_timer.sv" ^
  "%SRC_DIR%\gb_interrupt_ctrl.sv" ^
  "%SRC_DIR%\gb_dma_ctrl.sv" ^
  "%SRC_DIR%\gb_apu_noise_channel.sv" ^
  "%SRC_DIR%\gb_apu_wave_channel.sv" ^
  "%SRC_DIR%\gb_apu_pulse.sv" ^
  "%SRC_DIR%\gb_mbc1_mapper.sv" ^
  "%SRC_DIR%\gb_mbc3_mapper.sv" ^
  "%SRC_DIR%\gb_mbc5_mapper.sv" ^
  "%SRC_DIR%\gb_ppu_gbc.sv" ^
  "%SRC_DIR%\gb_gbc_core.sv" ^
  "%SIM_DIR%\tb_gb_gbc_rom.sv"
if errorlevel 1 goto :fail

call "%VIVADO_BIN%\xelab.bat" tb_gb_gbc_rom -s gbc_rom_snapshot -mt off
if errorlevel 1 goto :fail

call "%VIVADO_BIN%\xsim.bat" gbc_rom_snapshot -runall %*
if errorlevel 1 goto :fail

popd
exit /b 0

:fail
popd
exit /b 1
