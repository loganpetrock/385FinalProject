@echo off
setlocal
set VIVADO=C:\Xilinx\Vivado\2022.2\bin
set SRC=%~dp0..\project_1.srcs
set TESTDIR=%~dp0..\..\..\tmp\mbc5-mapper

if not exist "%TESTDIR%" mkdir "%TESTDIR%"
pushd "%TESTDIR%" || exit /b 1
call "%VIVADO%\xvlog.bat" -sv "%SRC%\sources_1\new\gb_mbc5_mapper.sv" "%SRC%\sim_1\new\tb_gb_mbc5_mapper.sv" || exit /b 1
call "%VIVADO%\xelab.bat" tb_gb_mbc5_mapper -s mbc5_mapper_snapshot -mt off || exit /b 1
call "%VIVADO%\xsim.bat" mbc5_mapper_snapshot -runall || exit /b 1
popd
