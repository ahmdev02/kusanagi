@echo off
rem Pasang Kusanagi (paket uji, belum ditandatangani) untuk pemakai Windows ini saja.
rem PlayerDebugMode=1 membuat Premiere mau memuat extension yang belum ditandatangani.
setlocal
set "T=%APPDATA%\Adobe\CEP\extensions\com.masjaya.kusanagi"
if /i "%~1"=="/copot" (
  for %%V in (11 12 13) do reg delete "HKCU\Software\Adobe\CSXS.%%V" /v PlayerDebugMode /f >nul 2>&1
  echo Mode developer extension Adobe dimatikan.
  pause
  exit /b 0
)
if not exist "%~dp0extension\CSXS\manifest.xml" (
  echo Ekstrak dulu semua isi zip, lalu jalankan lagi file ini.
  pause
  exit /b 1
)
robocopy "%~dp0extension" "%T%" /E >nul
if errorlevel 8 (
  echo Gagal menyalin ke %T%
  pause
  exit /b 1
)
for %%V in (11 12 13) do reg add "HKCU\Software\Adobe\CSXS.%%V" /v PlayerDebugMode /t REG_SZ /d 1 /f >nul
echo Selesai. Buka Premiere, buka project, lalu tekan Alt+Space.
pause
