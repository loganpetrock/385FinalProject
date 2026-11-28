@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SRC=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK=%PROJECT_DIR%\project_1.sim\ppu_regression"

if not exist "%WORK%" mkdir "%WORK%" || exit /b 1
pushd "%WORK%" || exit /b 1

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%PROJECT_DIR%\cpu_test\cpu_bram_models.sv" ^
  "%SRC%\gb_ppu.sv" "%SRC%\gb_framebuffer.sv" ^
  "%SIM%\tb_gb_ppu_vram.sv" "%SIM%\tb_gb_ppu.sv"
if errorlevel 1 goto :failed

call :run_test tb_gb_ppu_vram
if errorlevel 1 goto :failed
call :run_test tb_gb_ppu
if errorlevel 1 goto :failed

popd
exit /b 0

:run_test
call "%VIVADO_BIN%\xelab.bat" %~1 -s %~1_snapshot -mt off
if errorlevel 1 exit /b 1
call "%VIVADO_BIN%\xsim.bat" %~1_snapshot -runall -log %~1.log
if errorlevel 1 exit /b 1
findstr /b /c:"PASS: " "%~1.log" >nul
exit /b %ERRORLEVEL%

:failed
echo PPU regression failed. Check logs in "%WORK%".
popd
exit /b 1
