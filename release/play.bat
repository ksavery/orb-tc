@echo off
rem Orb of Dilaaria on the Wolf3D TC. Double-click to play. Uses the UZDoom in
rem the uzdoom folder next to this file; set UZDOOM to another uzdoom.exe to use
rem that one instead.
rem
rem Settings (orb.ini) and the log (play.log) are kept next to the game, or in
rem %LOCALAPPDATA%\Orb-TC when Windows won't let anything be written here
rem (Program Files, a folder OneDrive keeps online). If UZDoom stops before it has
rem finished starting up, it's tried again with OpenGL, which is then kept
rem (delete use-opengl.txt beside the log to go back).
setlocal EnableDelayedExpansion

rem Wait minimized behind the game, rather than as an open window
if not defined ORB_LAUNCHED (
	set "ORB_LAUNCHED=1"
	start "Orb of Dilaaria" /min cmd /c ""%~f0" %*"
	exit /b
)

cd /d "%~dp0"
if not defined UZDOOM if exist "%~dp0uzdoom\uzdoom.exe" set "UZDOOM=%~dp0uzdoom\uzdoom.exe"
if not defined UZDOOM set "UZDOOM=uzdoom"

set "DATA=%~dp0"
copy /y nul "%~dp0.writetest" >nul 2>&1
if exist "%~dp0.writetest" (
	del "%~dp0.writetest" >nul 2>&1
) else (
	set "DATA=%LOCALAPPDATA%\Orb-TC\"
	if not exist "!DATA!" mkdir "!DATA!"
	if not exist "!DATA!orb.ini" if exist "%~dp0orb.ini" copy "%~dp0orb.ini" "!DATA!" >nul
)

set FILES=-iwad Wolf3D-TC.ipk3 -file Orb.pk3 Orb-data.pk3 VSWAP.ODL GAMEMAPS.ODL MAPHEAD.ODL MAPEXTRA.ODL +set g_initial 0
set "RENDER="
if exist "%DATA%use-opengl.txt" set "RENDER=+vid_preferbackend 0"

rem The DOS game's field of view (80 degrees) the first time; yours after that
set "FIRST=+set fov 80 +set orb_fovset true"
findstr /b /c:"orb_fovset=true" "%DATA%orb.ini" >nul 2>&1 && set "FIRST="

"%UZDOOM%" %FILES% -config "%DATA%orb.ini" +logfile "%DATA%play.log" %RENDER% %FIRST% %*
set "CODE=%ERRORLEVEL%"

rem Quit normally, already on OpenGL, or it got as far as the game: done
if "%CODE%"=="0" exit /b 0
if defined RENDER exit /b %CODE%
findstr /c:"Init complete." "%DATA%play.log" >nul 2>&1 && exit /b %CODE%

rem It stopped while starting up, most often Vulkan on basic graphics: OpenGL
rem from now on, keeping the first try's log
copy /y "%DATA%play.log" "%DATA%play-vulkan.log" >nul 2>&1
echo UZDoom stopped while starting up (code %CODE%), so OpenGL is used instead.> "%DATA%use-opengl.txt"
"%UZDOOM%" %FILES% -config "%DATA%orb.ini" +logfile "%DATA%play.log" +vid_preferbackend 0 %FIRST% %*
exit /b %ERRORLEVEL%
