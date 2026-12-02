@echo off
setlocal

rem CPU/PPU integration: isolated full-wrapper regression runner.

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "CPU_DIR=%PROJECT_DIR%\..\..\385_Final_CPU\T80"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\cpu_ppu_integration_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
mkdir "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvhdl.bat" ^
  "%CPU_DIR%\T80_Pack.vhd" ^
  "%CPU_DIR%\T80_ALU.vhd" ^
  "%CPU_DIR%\T80_MCode.vhd" ^
  "%CPU_DIR%\T80_Reg.vhd" ^
  "%CPU_DIR%\T80.vhd" ^
  "%CPU_DIR%\GBse.vhd"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xvlog.bat" -sv -d FOUR_BAR_TEST_ROM ^
  "%~dp0cpu_bram_models.sv" ^
  "%SOURCE_DIR%\sm83_wrapper.sv" ^
  "%SOURCE_DIR%\Memory_Wrapper.sv" ^
  "%SOURCE_DIR%\Latency_Controller.sv" ^
  "%SOURCE_DIR%\CPU_top.sv" ^
  "%SOURCE_DIR%\gb_ppu.sv" ^
  "%SOURCE_DIR%\gb_cpu_wrapper.sv" ^
  "%SOURCE_DIR%\gb_ppu_wrapper.sv" ^
  "%SOURCE_DIR%\gb_cpu_ppu_top.sv" ^
  "%SIM_DIR%\tb_gb_cpu_ppu_top.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" tb_gb_cpu_ppu_top -s cpu_ppu_top_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" cpu_ppu_top_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: CPU wrote completion marker and halted" "xsim.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo CPU/PPU integration regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%

:failed_no_pass
echo CPU/PPU integration regression did not report its required PASS marker.
popd
exit /b 1

:failed_before_pushd
set "TEST_EXIT=%ERRORLEVEL%"
echo CPU/PPU integration regression setup failed with exit code %TEST_EXIT%.
exit /b %TEST_EXIT%
