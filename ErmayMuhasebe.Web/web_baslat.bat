@echo off
title Ermay On Muhasebe (Flutter Web)
setlocal

echo ===================================================
echo   ERMAY ON MUHASEBE - FLUTTER WEB
echo   Adres: http://localhost:8080
echo ===================================================
echo.

cd /d "%~dp0"

:: Eger eski bir 8080 portu aciksa temizle
for /f "tokens=5" %%a in ('netstat -aon 2^>nul ^| find ":8080" ^| find "LISTENING"') do (
    taskkill /F /PID %%a >nul 2>&1
)

:: Her baslatmada guncel kaynak koddan derle (eski build sunulmasin)
set "FLUTTER_BIN=flutter"
if exist "C:\src\flutter\bin\flutter.bat" set "FLUTTER_BIN=C:\src\flutter\bin\flutter.bat"
echo [BILGI] Kaynak kod derleniyor, lutfen bekleyin...
call "%FLUTTER_BIN%" build web --release
if errorlevel 1 (
    echo [HATA] Derleme basarisiz oldu. Yukaridaki hatayi kontrol edin.
    pause
    exit /b 1
)

:: Tarayicida ac
start http://localhost:8080

:: Python ile aninda ve en hizli sekilde sun
python -m http.server 8080 --directory build\web

pause
