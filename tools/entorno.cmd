@echo off
rem Entra al entorno «store» (UWP) de Visual Studio. Lo llaman lanzar.cmd, enlazar.cmd y semilla.ps1.
rem Busca la instalación con vswhere: vale cualquier edición de Visual Studio 2022 que tenga el
rem compilador de C++ y el componente de UWP para C++.
set "VSINST=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
if not exist "%VSINST%\vswhere.exe" (
  echo No encuentro Visual Studio: falta "%VSINST%\vswhere.exe"
  exit /b 1
)
rem Desde su carpeta y sin comillas delante: con ellas, for /f parte la ruta por el primer espacio.
set "VSRAIZ="
pushd "%VSINST%"
for /f "usebackq delims=" %%i in (`.\vswhere.exe -latest -products * -version "[17.0,18.0)" -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "VSRAIZ=%%i"
popd
rem vcvarsall tambien llama a vswhere, y lo busca en el PATH.
set "PATH=%PATH%;%VSINST%"
if not defined VSRAIZ (
  echo No encuentro Visual Studio 2022 con las herramientas de C++
  exit /b 1
)
call "%VSRAIZ%\VC\Auxiliary\Build\vcvarsall.bat" x64 store >nul
if errorlevel 1 (
  echo vcvarsall x64 store fallo: revisa que este el componente de UWP para C++
  exit /b 1
)
if not defined INCLUDE (
  echo vcvarsall no dejo el entorno puesto
  exit /b 1
)
exit /b 0
