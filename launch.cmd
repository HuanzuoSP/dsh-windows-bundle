@echo off
setlocal EnableExtensions DisableDelayedExpansion

for %%I in ("%~dp0.") do set "BUNDLE_ROOT=%%~fI"

set "DSH_BUNDLE_ROOT=%BUNDLE_ROOT%"
set "DSH_HOME=%BUNDLE_ROOT%\data\dsh-home"
set "ELECTRON_USER_DATA=%BUNDLE_ROOT%\data\electron-user-data"
set "APP_EXE="
if exist "%BUNDLE_ROOT%\app\win-unpacked\DeepSeek Harness.exe" set "APP_EXE=%BUNDLE_ROOT%\app\win-unpacked\DeepSeek Harness.exe"
if not defined APP_EXE if exist "%BUNDLE_ROOT%\build\dsh\win-unpacked\DeepSeek Harness.exe" set "APP_EXE=%BUNDLE_ROOT%\build\dsh\win-unpacked\DeepSeek Harness.exe"

set "DSH_MSYS2_RUNTIME_ROOT="
if exist "%BUNDLE_ROOT%\msys2\usr\bin\bash.exe" set "DSH_MSYS2_RUNTIME_ROOT=%BUNDLE_ROOT%\msys2"

if /I "%~1"=="--print-config" (
  echo DSH_BUNDLE_ROOT=%DSH_BUNDLE_ROOT%
  echo DSH_HOME=%DSH_HOME%
  echo ELECTRON_USER_DATA=%ELECTRON_USER_DATA%
  echo DSH_MSYS2_RUNTIME_ROOT=%DSH_MSYS2_RUNTIME_ROOT%
  if defined APP_EXE (echo APP_EXE=%APP_EXE%) else (echo APP_EXE=^<missing^>)
  exit /b 0
)

if not defined APP_EXE (
  echo DSH app not found.
  echo Expected one of:
  echo   %BUNDLE_ROOT%\app\win-unpacked\DeepSeek Harness.exe
  echo   %BUNDLE_ROOT%\build\dsh\win-unpacked\DeepSeek Harness.exe
  exit /b 1
)

if not exist "%DSH_HOME%" (
  mkdir "%DSH_HOME%"
  if errorlevel 1 exit /b 1
)
if not exist "%ELECTRON_USER_DATA%" (
  mkdir "%ELECTRON_USER_DATA%"
  if errorlevel 1 exit /b 1
)

"%APP_EXE%" "--user-data-dir=%ELECTRON_USER_DATA%" %*
exit /b %ERRORLEVEL%
