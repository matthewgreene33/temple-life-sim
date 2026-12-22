@echo off
setlocal
cd /d "%~dp0"
echo Temple Life Sim - Talk To playtest
echo 1. You stole something. A friend saw you.
echo 2. You saw a thief. They want your silence.
echo 3. Launch the normal game.
choice /c 123 /n /m "Choose 1, 2 or 3: "
set "scenario=res://scenes/talk_playtest.tscn"
if errorlevel 2 set "scenario=res://scenes/talk_playtest.tscn -- witness"
if errorlevel 3 set "scenario="
if exist TempleLifeSim.exe (
    start "" TempleLifeSim.exe %scenario%
    exit /b
)
set "engine=godot"
for %%G in (Godot_v4*.exe) do if exist "%%G" set "engine=%%~fG"
if exist godot.exe set "engine=%cd%\godot.exe"
"%engine%" --headless --editor --import
if errorlevel 1 (
    echo Place a Godot 4.8 Windows editor executable beside this launcher and try again.
    pause
    exit /b 1
)
"%engine%" %scenario%
