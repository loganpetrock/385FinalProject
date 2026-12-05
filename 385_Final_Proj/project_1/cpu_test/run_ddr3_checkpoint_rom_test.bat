@echo off
setlocal

if not defined VIVADO_BIN set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "COE_FILE=%PROJECT_DIR%\project_1.srcs\sources_1\ip\Test_ROM\test_program.coe"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\ddr3_checkpoint_rom_regression"
set "MEM_FILE=%WORK_DIR%\checkpoint_rom.mem"
set "MEM_FILE_FWD=%MEM_FILE:\=/%"

if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd
mkdir "%WORK_DIR%"
if errorlevel 1 goto :failed_before_pushd

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0coe_to_mem.ps1" -CoePath "%COE_FILE%" -MemPath "%MEM_FILE%"
if errorlevel 1 goto :failed_before_pushd
for /f %%N in ('powershell -NoProfile -Command "(Get-Content -LiteralPath '%MEM_FILE%').Count"') do set "ROM_BYTES=%%N"
if not defined ROM_BYTES goto :failed_before_pushd

pushd "%WORK_DIR%"
call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%SOURCE_DIR%\gb_checkpoint_rom_source.sv" ^
  "%SOURCE_DIR%\gb_cartridge_rom_bridge.sv" ^
  "%SOURCE_DIR%\gb_async_req_rsp_bridge.sv" ^
  "%SOURCE_DIR%\gb_mig_rom_reader.sv" ^
  "%SOURCE_DIR%\gb_ddr3_rom_subsystem.sv" ^
  "%SOURCE_DIR%\gb_mig_rom_loader.sv" ^
  "%SOURCE_DIR%\gb_ddr3_rom_image_controller.sv" ^
  "%SIM_DIR%\tb_gb_ddr3_checkpoint_rom.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" tb_gb_ddr3_checkpoint_rom ^
  -s ddr3_checkpoint_rom_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" ddr3_checkpoint_rom_snapshot ^
  -testplusarg "ROM_MEM=%MEM_FILE_FWD%" ^
  -testplusarg "ROM_BYTES=%ROM_BYTES%" -runall
if errorlevel 1 goto :failed
findstr /C:"PASS: loaded complete PC ROM into DDR and read it through cached CPU path" "xsim.log" >nul
if errorlevel 1 goto :failed_no_pass

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo DDR3 checkpoint-ROM regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%

:failed_no_pass
echo DDR3 checkpoint-ROM regression did not report its required PASS marker.
popd
exit /b 1

:failed_before_pushd
set "TEST_EXIT=%ERRORLEVEL%"
echo DDR3 checkpoint-ROM regression setup failed with exit code %TEST_EXIT%.
exit /b %TEST_EXIT%
