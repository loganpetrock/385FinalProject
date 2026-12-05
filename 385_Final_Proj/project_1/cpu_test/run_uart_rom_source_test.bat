@echo off
setlocal
set VIVADO=C:\Xilinx\Vivado\2022.2\bin
set SRC=%~dp0..\project_1.srcs
set TESTDIR=%~dp0..\..\..\tmp\uart-rom-source

if not exist "%TESTDIR%" mkdir "%TESTDIR%"
pushd "%TESTDIR%" || exit /b 1

call "%VIVADO%\xvlog.bat" -sv "%SRC%\sources_1\new\gb_uart_rom_source.sv" "%SRC%\sim_1\new\tb_gb_uart_rom_source.sv" || exit /b 1
call "%VIVADO%\xelab.bat" tb_gb_uart_rom_source -s uart_rom_source_snapshot -mt off || exit /b 1
call "%VIVADO%\xsim.bat" uart_rom_source_snapshot -runall || exit /b 1
popd
