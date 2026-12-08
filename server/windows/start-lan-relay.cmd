@echo off
cd /d "%~dp0"
set "AIRHAND_DISCOVERABLE=1"
airhand-server.exe
pause
