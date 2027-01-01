@echo off
rem Builds everything for a release:
rem   native\  -> build\pilotbots.dll, build\PilotBotsSetupHelper.exe  (x64, static CRT, own MinHook copy,
rem              version resources from native\src\version.h)
rem   copies them into installer\payload and installer\ferramentas
rem   installer\PilotBots.iss -> release\PilotBots_R1Delta_Setup_<version>.exe and ..._TitanPaint.exe (+ release\pilotbots.dll)
rem Needs Visual Studio (C++ desktop workload) and Inno Setup 6.
setlocal
cd /d "%~dp0"

set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq delims=" %%i in (`call "%VSWHERE%" -latest -products * -property installationPath`) do set "VS=%%i"
if not defined VS (echo Visual Studio not found & exit /b 1)
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1

if not exist build\obj mkdir build\obj
set MH=native\thirdparty\minhook
set CFLAGS=/nologo /O2 /MT /W3 /EHsc /std:c++17 /DNDEBUG /DWIN32_LEAN_AND_MEAN

rc /nologo /fo build\obj\pilotbots.res native\src\pilotbots.rc || exit /b 1
rc /nologo /fo build\obj\setup_helper.res native\tools\setup_helper.rc || exit /b 1
cl %CFLAGS% /LD /I%MH%\include /Fobuild\obj\ native\src\pilotbots.cpp %MH%\src\hook.c %MH%\src\buffer.c %MH%\src\trampoline.c %MH%\src\hde\hde64.c build\obj\pilotbots.res /Febuild\pilotbots.dll /link /NOLOGO || exit /b 1
cl %CFLAGS% /Fobuild\obj\ native\tools\setup_helper.cpp build\obj\setup_helper.res /Febuild\PilotBotsSetupHelper.exe /link /NOLOGO || exit /b 1

if not exist installer\payload\POMotorNativoBots mkdir installer\payload\POMotorNativoBots
if not exist installer\ferramentas mkdir installer\ferramentas
if exist installer\ferramentas\pbinject.exe del installer\ferramentas\pbinject.exe
if exist build\pbinject.exe del build\pbinject.exe
copy /y build\pilotbots.dll installer\payload\POMotorNativoBots\ >nul || exit /b 1
copy /y build\PilotBotsSetupHelper.exe installer\ferramentas\ >nul || exit /b 1

set "ISCC=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" (echo Inno Setup 6 not found & exit /b 1)
"%ISCC%" /Q installer\PilotBots.iss || exit /b 1
rem the same installer with the Titan paint addon (installer\payload\POTitanPaint, made by test\titan-paint)
if exist installer\payload\POTitanPaint\addoninfo.txt ("%ISCC%" /Q /DTitanPaint installer\PilotBots.iss || exit /b 1) else echo NO TITAN PAINT INSTALLER: installer\payload\POTitanPaint not found
copy /y build\pilotbots.dll release\ >nul

echo.
echo BUILD OK - release\
dir /b release
