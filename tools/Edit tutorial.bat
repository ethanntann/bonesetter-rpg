@echo off
cd /d "%~dp0"
python dialogue_editor.py --tutorial
if errorlevel 1 pause
