@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."

call "%~dp0run_mig_wrapper_synth.bat"
if errorlevel 1 exit /b %ERRORLEVEL%

call "%VIVADO_BIN%\vivado.bat" -mode batch ^
  -log "%PROJECT_DIR%\project_1.sim\combined_ddr3_build.log" ^
  -journal "%PROJECT_DIR%\project_1.sim\combined_ddr3_build.jou" ^
  -source "%PROJECT_DIR%\ddr3\build_combined_ddr3.tcl"
exit /b %ERRORLEVEL%
