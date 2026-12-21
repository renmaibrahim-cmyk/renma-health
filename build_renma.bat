@echo off
setlocal

cd /d "%~dp0"

echo ==========================================
echo RENMA HEALTH - Build with Auto Update
echo ==========================================

for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMddHHmmss"') do set VERSION=%%i

echo {"version":"%VERSION%"}> web\version.json

echo.
echo RENMA version: %VERSION%
echo Building Flutter Web...
echo.

call flutter build web

if errorlevel 1 (
  echo.
  echo BUILD FAILED.
  pause
  exit /b 1
)

echo.
echo BUILD SUCCESSFUL.
echo Deploy this folder to the SAME Netlify site:
echo build\web
echo.
pause