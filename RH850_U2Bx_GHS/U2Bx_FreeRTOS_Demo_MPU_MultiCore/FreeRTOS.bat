@echo off
setlocal EnableDelayedExpansion
set Filename=%~n0
set EXIT_CODE=0

IF /I "%~1"=="help" GOTO :Help
IF /I "%~1"=="-help" GOTO :Help
IF /I "%~1"=="--help" GOTO :Help
IF /I "%~1"=="-h" GOTO :Help
IF NOT "%~1"=="" (
echo Unknown argument: %~1
set EXIT_CODE=1
GOTO :Help
)

echo **************************************************************************
echo Run %Filename% ...
echo ***************************************************************************
echo.
IF "%GNUMAKE%" == "" (GOTO :noGnuMake) ELSE (GOTO :GnuMake)

:noGnuMake
echo If you have make.exe located in a different directory
echo then your standard path, please add a local
echo user variable named 'GNUMAKE' to your Windows
echo environment variables and specified the location
echo of make.exe by using this variable.
echo.
echo Your current path variable is
echo.
echo %path%
echo.
echo ***************************************************************************
GOTO :continue

:GnuMake
set path=%GNUMAKE%
echo Found user variable GNUMAKE ...
echo ***************************************************************************
echo Temporary modify path variable to be sure to use correct make, shell...
echo path = %path%
echo **************************************************************************
GOTO :continue

:continue

SETLOCAL

SET ROOT_FOLDER=.\

IF "%COMPILER_INSTALL_DIR%"=="" (
SET COMPILER_INSTALL_DIR=C:\ghs_rh850\comp_202514
)

If not exist "%ROOT_FOLDER%" (
echo Error: the folder %ROOT_FOLDER% does not exist.
GOTO :BuildFailed
)

If not exist "%COMPILER_INSTALL_DIR%" (
echo Error: the GHS compiler directory %COMPILER_INSTALL_DIR% does not exist.
echo Set COMPILER_INSTALL_DIR to the directory of the GHS compiler.
GOTO :BuildFailed
)

SET OPTION=no

IF "%OPTION%"=="no" (
echo ===========================================================================
echo                            CLEAN AND RE-BUILD
echo ===========================================================================
make -f FreeRTOS.mak clean
make -f FreeRTOS.mak clean_all
make -f FreeRTOS.mak App_FreeRTOS.out
set BUILD_ERROR=!ERRORLEVEL!
)

IF NOT "%BUILD_ERROR%"=="0" GOTO :BuildFailed
IF NOT EXIST "obj\ghs\App_FreeRTOS.out" GOTO :BuildFailed

echo.
echo ===========================================================================
echo                        BUILD SUCCEEDED
echo ===========================================================================
echo Output files: obj\ghs\App_FreeRTOS.out, App_FreeRTOS.map, App_FreeRTOS.s37
GOTO :End

:BuildFailed
echo.
echo ===========================================================================
echo                        BUILD FAILED
echo ===========================================================================
echo See the error messages above. Show the help: FreeRTOS.bat help
set EXIT_CODE=1
GOTO :End

:Help
echo.
echo ===========================================================================
echo                     HELP TO BUILD THE FREERTOS DEMO
echo ===========================================================================
echo FreeRTOS.bat cleans and builds the demo with the GHS compiler for RH850.
echo.
echo Commands in a Command Prompt:
echo   cd /d %~dp0
echo   set COMPILER_INSTALL_DIR=C:\ghs\comp_202514
echo   set GNUMAKE=C:\Program Files (x86)\GnuWin32\bin
echo   FreeRTOS.bat
echo.
echo   COMPILER_INSTALL_DIR: directory of the GHS compiler. Needed only when
echo   the compiler is not in C:\ghs_rh850\comp_202514.
echo   GNUMAKE: directory of make.exe. Needed only when make.exe is not in
echo   the PATH.
echo.
echo Result: BUILD SUCCEEDED, with the output files in obj\ghs:
echo   App_FreeRTOS.out    Executable for the GHS MULTI debugger
echo   App_FreeRTOS.map    Memory map of the linker
echo   App_FreeRTOS.s37    S-record file for a flash programmer
echo Or BUILD FAILED, after the error messages of make and of the compiler.
echo.
echo The demo folder must stay in the FreeRTOS repository, in
echo FreeRTOS\Demo\ThirdParty\Partner-Supported-Demos\RH850_U2Bx_GHS:
echo FreeRTOS.mak finds the kernel and the port with relative paths.
echo ===========================================================================

:End

ENDLOCAL & set EXIT_CODE=%EXIT_CODE%

@echo on
@exit /b %EXIT_CODE%
