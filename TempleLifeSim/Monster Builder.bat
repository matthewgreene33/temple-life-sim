@echo off
title Temple Life Sim - Monster Builder
cd /d "%~dp0"
"%~dp0MonsterBuilder\python\python.exe" "%~dp0MonsterBuilder\app\monster_builder.py" %*
if errorlevel 1 pause
