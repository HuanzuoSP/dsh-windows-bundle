@echo off
setlocal EnableExtensions DisableDelayedExpansion
if defined DSH_VCVARS64 goto activate
if /i "%VSCMD_ARG_TGT_ARCH%"=="x64" goto check
set "finder=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%finder%" goto missing
for /f "usebackq delims=" %%i in (`"%finder%" -products * -all -property installationPath`) do (
  if exist "%%i\Common7\Tools\VsDevCmd.bat" for /d %%v in ("%%i\VC\Tools\MSVC\*") do (
    if exist "%%v\bin\Hostx64\x64\cl.exe" (
      set "devcmd=%%i\Common7\Tools\VsDevCmd.bat"
      goto dev
    )
  )
)
goto missing
:dev
call "%devcmd%" -no_logo -arch=x64 -host_arch=x64 >nul
if errorlevel 1 goto missing
goto check
:activate
if not exist "%DSH_VCVARS64%" goto missing
call "%DSH_VCVARS64%" >nul
if errorlevel 1 goto missing
:check
if /i not "%VSCMD_ARG_TGT_ARCH%"=="x64" goto missing
where.exe cl.exe >nul 2>&1 || goto missing
if not exist "%WindowsSdkDir%Include\%WindowsSDKVersion%\cppwinrt\winrt\Windows.Foundation.h" goto missing
if not exist "%WindowsSdkDir%Lib\%WindowsSDKVersion%\um\x64\windowsapp.lib" goto missing
if /i "%~1"=="--check" exit /b 0
echo [app-cast] MSVC %VCToolsVersion% Windows SDK %WindowsSDKVersion%
"%DSH_CAST_NODE%" native\build.mjs --arch x64
exit /b %errorlevel%
:missing
echo Install Visual Studio Build Tools with x64 C++ tools and Windows SDK, or set DSH_VCVARS64 to vcvars64.bat. 1>&2
exit /b 1
