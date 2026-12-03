@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\cpu_ppu_ddr3_core_structure_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
mkdir "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%SIM_DIR%\tb_gb_cpu_ppu_ddr3_core_structure.sv" ^
  "%SOURCE_DIR%\gb_cpu_ppu_ddr3_core.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" tb_gb_cpu_ppu_ddr3_core_structure ^
  -s cpu_ppu_ddr3_core_structure_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" cpu_ppu_ddr3_core_structure_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: DDR3 core holds CPU/PPU reset until the checkpoint ROM is available" "xsim.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
popd
exit /b %TEST_EXIT%

:failed_no_pass
popd
exit /b 1
