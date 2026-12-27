@echo off
rem Compila el port dentro del entorno «store» (UWP) de Visual Studio.
rem Uso: lanzar.cmd <compdb.json> <carpeta_salida> [--jobs N] [--solo=grupos] [--archivos=a.cpp]
call "%~dp0entorno.cmd" || exit /b 1
py -3 -X utf8 "%~dp0compile_check.py" %*
