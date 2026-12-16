@echo off
rem Game Mode Boost (version B interna): analisis del equipo, pantallas, niveles, juegos y registros.
rem Usa Windows PowerShell, que viene incluido en Windows 10 y 11.
set "MJ_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%MJ_PS%" goto sinps
"%MJ_PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\AjustesTecnicos.ps1" %*
if errorlevel 9009 goto sinps
exit /b %errorlevel%

:sinps
echo.
echo  Game Mode Boost necesita Windows PowerShell, que viene incluido en Windows 10 y 11,
echo  pero en este equipo no se encontro o esta bloqueado.
echo.
echo  Que puedes hacer:
echo   1. Abre Inicio y escribe "Windows PowerShell". Si no aparece, instala las
echo      actualizaciones pendientes de Windows Update y prueba de nuevo.
echo   2. Si es una PC del trabajo o del colegio, puede que el administrador lo haya
echo      bloqueado. En ese caso Game Mode Boost no puede funcionar en este equipo.
echo   3. Si nada de esto funciona, reporta el problema en la pagina del proyecto en GitHub.
echo.
pause
exit /b 1
