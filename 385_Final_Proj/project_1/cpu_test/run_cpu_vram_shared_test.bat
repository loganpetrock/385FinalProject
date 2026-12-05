@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\cpu_vram_shared_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
mkdir "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%~dp0cpu_bram_models.sv" ^
  "%SOURCE_DIR%\gb_mbc5_mapper.sv" ^
  "%SOURCE_DIR%\Memory_Wrapper.sv" ^
  "%SIM_DIR%\CPU_VRAM_shared_tb.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" CPU_VRAM_shared_tb -s cpu_vram_shared_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" cpu_vram_shared_snapshot -runall
if errorlevel 1 goto :failed

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo Shared CPU/PPU VRAM regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%

:failed_before_pushd
set "TEST_EXIT=%ERRORLEVEL%"
echo Shared CPU/PPU VRAM regression setup failed with exit code %TEST_EXIT%.
exit /b %TEST_EXIT%
