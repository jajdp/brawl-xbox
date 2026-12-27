@echo off
rem Enlaza con lld dentro del entorno «store» (UWP) de Visual Studio, que es quien pone LIB:
rem de ahí salen WindowsApp.lib y el CRT de la tienda.
rem Uso: enlazar.cmd <carpeta_obj> <carpeta_obj_2> <salida.exe> [--excluir=a,b]
call "%~dp0entorno.cmd" || exit /b 1
py -3 -X utf8 "%~dp0enlazar_uwp.py" %*
