@echo off
setlocal
if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\sdcard_rom_source_regression"
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
mkdir "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
pushd "%WORK_DIR%"
call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%PROJECT_DIR%\project_1.srcs\sim_1\new\tb_gb_sdcard_rom_source.sv" ^
  "%PROJECT_DIR%\project_1.srcs\sources_1\new\gb_sdcard_rom_source.sv"
if errorlevel 1 goto :failed
call "%VIVADO_BIN%\xelab.bat" tb_gb_sdcard_rom_source ^
  -s sdcard_rom_source_snapshot -mt off
if errorlevel 1 goto :failed
call "%VIVADO_BIN%\xsim.bat" sdcard_rom_source_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: SD source streamed two sectors with loader backpressure" xsim.log >nul
if errorlevel 1 goto :failed
popd
exit /b 0
:failed
set "TEST_EXIT=%ERRORLEVEL%"
popd
exit /b %TEST_EXIT%
