@echo off
setlocal

set "VIVADO_BIN=C:\Xilinx\Vivado\2022.2\bin"
set "PROJECT_DIR=%~dp0.."
set "CPU_DIR=%PROJECT_DIR%\..\..\385_Final_CPU\T80"
set "SOURCE_DIR=%PROJECT_DIR%\project_1.srcs\sources_1\new"
set "SIM_DIR=%PROJECT_DIR%\project_1.srcs\sim_1\new"
set "WORK_DIR=%PROJECT_DIR%\project_1.sim\cpu_regression"

if not exist "%WORK_DIR%" mkdir "%WORK_DIR%"
pushd "%WORK_DIR%"

call "%VIVADO_BIN%\xvhdl.bat" ^
  "%CPU_DIR%\T80_Pack.vhd" ^
  "%CPU_DIR%\T80_ALU.vhd" ^
  "%CPU_DIR%\T80_MCode.vhd" ^
  "%CPU_DIR%\T80_Reg.vhd" ^
  "%CPU_DIR%\T80.vhd" ^
  "%CPU_DIR%\GBse.vhd"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xvlog.bat" -sv ^
  "%~dp0cpu_bram_models.sv" ^
  "%SOURCE_DIR%\sm83_wrapper.sv" ^
  "%SOURCE_DIR%\Memory_Wrapper.sv" ^
  "%SOURCE_DIR%\Latency_Controller.sv" ^
  "%SOURCE_DIR%\CPU_top.sv" ^
  "%SIM_DIR%\CPU_top_tb.sv"
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xelab.bat" CPU_top_tb -s cpu_snapshot -mt off
if errorlevel 1 goto :failed

call "%VIVADO_BIN%\xsim.bat" cpu_snapshot -runall
if errorlevel 1 goto :failed

popd
exit /b 0

:failed
set "TEST_EXIT=%ERRORLEVEL%"
echo CPU regression failed with exit code %TEST_EXIT%.
popd
exit /b %TEST_EXIT%
