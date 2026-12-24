@echo off
rem Installs Speed Trap into %LOCALAPPDATA%\VODKA. For another folder, see README.md.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1" %*
pause
