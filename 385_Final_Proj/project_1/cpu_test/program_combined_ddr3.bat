@echo off
setlocal
if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
call "%VIVADO_BIN%\vivado.bat" -mode batch ^
  -log "%PROJECT_DIR%\project_1.sim\program_combined_ddr3.log" ^
  -journal "%PROJECT_DIR%\project_1.sim\program_combined_ddr3.jou" ^
  -source "%PROJECT_DIR%\ddr3\program_combined_ddr3.tcl"
exit /b %ERRORLEVEL%
