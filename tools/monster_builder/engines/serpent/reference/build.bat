@echo off
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
lib /nologo /def:msvcrt.def /machine:x64 /out:systemcrt.lib
cl /nologo /O2 /GS- /I. /c /TC raymarch.c shim.c
link /nologo /DLL /NOENTRY /NODEFAULTLIB /EXPORT:fr /EXPORT:frc /OUT:raymarch.dll raymarch.obj shim.obj systemcrt.lib
