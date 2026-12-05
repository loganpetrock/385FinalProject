@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\memory_wrapper_external_cartridge_regression"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
mkdir "%WORK_DIR%"
if errorlevel 1 exit /b %ERRORLEVEL%
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%~dp0cpu_bram_models.sv" ^
  "%SOURCE_DIR%\gb_mbc5_mapper.sv" ^
  "%SOURCE_DIR%\Memory_Wrapper.sv" ^
  "%SIM_DIR%\tb_memory_wrapper_external_cartridge.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" tb_memory_wrapper_external_cartridge ^
  -s memory_wrapper_external_cartridge_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" memory_wrapper_external_cartridge_snapshot -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: Memory_Wrapper selects and handshakes the external cartridge path" "xsim.log" >nul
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
