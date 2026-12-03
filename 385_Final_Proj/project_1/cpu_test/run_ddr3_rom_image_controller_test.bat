@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\ddr3_rom_image_controller_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
mkdir "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%SOURCE_DIR%\gb_cartridge_rom_bridge.sv" ^
  "%SOURCE_DIR%\gb_async_req_rsp_bridge.sv" ^
  "%SOURCE_DIR%\gb_mig_rom_reader.sv" ^
  "%SOURCE_DIR%\gb_ddr3_rom_subsystem.sv" ^
  "%SOURCE_DIR%\gb_mig_rom_loader.sv" ^
  "%SOURCE_DIR%\gb_ddr3_rom_image_controller.sv" ^
  "%SIM_DIR%\tb_gb_ddr3_rom_image_controller.sv"
if errorlevel 1 goto :failed
if not exist "xvlog.log" goto :failed_tool_launch
for %%F in ("xvlog.log") do if %%~zF EQU 0 goto :failed_tool_launch

call "%VIVADO_BIN%\xelab.bat" tb_gb_ddr3_rom_image_controller ^
  -s ddr3_rom_image_controller_snapshot -mt off
if errorlevel 1 goto :failed
if not exist "xelab.log" goto :failed_tool_launch
for %%F in ("xelab.log") do if %%~zF EQU 0 goto :failed_tool_launch

call "%VIVADO_BIN%\xsim.bat" ddr3_rom_image_controller_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: streamed 35-byte ROM into three masked DDR bursts and read it through the cached CPU path" "xsim.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo DDR3 ROM image-controller regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%

:failed_no_pass
echo DDR3 ROM image-controller regression did not report its required PASS marker.
popd
exit /b 1

:failed_tool_launch
echo A Xilinx tool exited without producing a log. Restart Windows, then rerun this regression.
popd
exit /b 1

:failed_before_pushd
set "TEST_EXIT=%ERRORLEVEL%"
echo DDR3 ROM image-controller regression setup failed with exit code %TEST_EXIT%.
exit /b %TEST_EXIT%
