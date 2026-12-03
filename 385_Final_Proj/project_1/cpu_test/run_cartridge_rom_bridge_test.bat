@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\cartridge_rom_bridge_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
mkdir "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%SOURCE_DIR%\gb_cartridge_rom_bridge.sv" ^
  "%SIM_DIR%\tb_gb_cartridge_rom_bridge.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" tb_gb_cartridge_rom_bridge ^
  -s cartridge_rom_bridge_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" cartridge_rom_bridge_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: cartridge ROM bridge completed directed and 32 randomized transactions" "xsim.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo Cartridge ROM bridge regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%

:failed_no_pass
echo Cartridge ROM bridge regression did not report its required PASS marker.
popd
exit /b 1

:failed_before_pushd
set "TEST_EXIT=%ERRORLEVEL%"
echo Cartridge ROM bridge regression setup failed with exit code %TEST_EXIT%.
exit /b %TEST_EXIT%
