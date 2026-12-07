@echo off
rem Orb of Dilaaria in safe mode, for computers play.bat doesn't run well on:
rem OpenGL in place of Vulkan, no dynamic lights, no shading/fog and no clouds.
rem These are saved like any other setting, so they stay that way when play.bat
rem is used again; they can all be turned back on in the options.
call "%~dp0play.bat" +vid_preferbackend 0 +g_dynamiclights 0 +orb_shading 0 +orb_clouds 0 %*
