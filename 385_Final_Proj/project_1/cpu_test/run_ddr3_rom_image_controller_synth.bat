@echo off
setlocal
if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\ddr3_rom_image_controller_synth"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
mkdir "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\vivado.bat" -mode batch -source "%PROJECT_DIR%\ddr3\verify_ddr3_rom_image_controller_synth.tcl"
if errorlevel 1 goto :failed
if not exist "vivado.log" goto :failed_tool_launch
for %%F in ("vivado.log") do if %%~zF EQU 0 goto :failed_tool_launch
findstr /C:"DDR3_IMAGE_CONTROLLER_SYNTHESIS_PASS" "vivado.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "SYNTH_EXIT=%ERRORLEVEL%"
echo DDR3 ROM image-controller synthesis failed with exit code %SYNTH_EXIT%.
popd
exit /b %SYNTH_EXIT%

:failed_tool_launch
echo Vivado exited without producing a log. Restart Windows, then rerun this synthesis check.
popd
exit /b 1

:failed_no_pass
echo DDR3 ROM image-controller synthesis did not report its required PASS marker.
popd
exit /b 1
