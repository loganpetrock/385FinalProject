@echo off
setlocal
set "VIVADO=C:\Xilinx\Vivado\2022.2\bin"
set "PROJ=%~dp0.."
set "SRC=%PROJ%\project_1.srcs"
set "WORK=%PROJ%\project_1.sim\mbc3_mapper_regression"
if not exist "%WORK%" mkdir "%WORK%"
pushd "%WORK%" || exit /b 1
call "%VIVADO%\xvlog.bat" -sv "%SRC%\sources_1\new\gb_mbc3_mapper.sv" "%SRC%\sim_1\new\tb_gb_mbc3_mapper.sv" || goto fail
call "%VIVADO%\xelab.bat" tb_gb_mbc3_mapper -s mbc3_mapper_snapshot -mt off || goto fail
call "%VIVADO%\xsim.bat" mbc3_mapper_snapshot -runall || goto fail
findstr /b /c:"PASS: MBC3" xsim.log >nul || goto fail
popd
exit /b 0
:fail
popd
exit /b 1
