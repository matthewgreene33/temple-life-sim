@echo off
rem Builds the unmodified Mantis raymarcher (docs/art/mantis/restored/mantis/core/raymarch.c)
rem into ..\build\raymarch.dll with Visual Studio's compiler. The tiny headers and shim here
rem stand in for a missing Windows SDK; with a full SDK installed they are not needed.
cd /d "%~dp0"
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
if not exist ..\build mkdir ..\build
lib /nologo /def:msvcrt.def /machine:x64 /out:..\build\systemcrt.lib
cl /nologo /O2 /GS- /I. /c /TC ..\..\..\mantis\restored\mantis\core\raymarch.c shim.c /Fo..\build\
link /nologo /DLL /NOENTRY /NODEFAULTLIB /EXPORT:fr /OUT:..\build\raymarch.dll ..\build\raymarch.obj ..\build\shim.obj ..\build\systemcrt.lib
