@echo off
setlocal
cd /d "%~dp0"
where node >nul 2>nul || goto :missing
where npm >nul 2>nul || goto :missing
node -e "let [a,b]=process.versions.node.split('.').map(Number);process.exit((a===24 && b>=15)||a>=26?0:1)"
if errorlevel 1 goto :missing
echo Attra 1.0.98 - Preparando el piloto para dos moviles...
call npm ci --no-fund --no-audit --ignore-scripts
if errorlevel 1 goto :failed
call npm --prefix server ci --no-fund --no-audit --ignore-scripts --omit=dev
if errorlevel 1 goto :failed
node run.mjs --check
if errorlevel 1 goto :failed
if /I "%~1"=="--check" goto :done
node run.mjs
if errorlevel 1 goto :failed
:done
pause
exit /b 0
:missing
echo Instala Node.js 24 LTS desde la version 24.15 en https://nodejs.org/ y vuelve a abrir este archivo.
pause
exit /b 1
:failed
echo Piloto sin completar. Consulta LEEME.txt. No envies claves ni registros de Firebase por chat.
pause
exit /b 1
