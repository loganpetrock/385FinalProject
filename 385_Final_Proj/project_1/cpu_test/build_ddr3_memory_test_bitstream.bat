@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SCRIPT=%PROJECT_DIR%\ddr3\hardware_test\build_memory_test_bitstream.tcl"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\ddr3_memory_test_build"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
mkdir "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\vivado.bat" -mode batch -nolog -nojournal ^
  -source "%SCRIPT%"
set "TEST_EXIT=%ERRORLEVEL%"

popd
exit /b %TEST_EXIT%
