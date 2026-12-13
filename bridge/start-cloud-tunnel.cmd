@echo off
title EldiruKu AGY Cloud Bridge + Tunnel
echo Menjalankan EldiruKu AGY Cloud Bridge di http://127.0.0.1:48321 ...
echo Salin Bearer Token yang muncul di bawah ke tab "AI & Konteks" di aplikasi Flutter EldiruKu.
echo.
start "AGY Cloud Bridge" cmd /k node "%~dp0agy-cloud-bridge.mjs"
where cloudflared >nul 2>nul
if %errorlevel%==0 (
  echo Menyalakan Cloudflare Quick Tunnel HTTPS...
  cloudflared tunnel --url http://127.0.0.1:48321
) else (
  echo [INFO] cloudflared belum terpasang. Pasang via: winget install Cloudflare.cloudflared
  echo Atau gunakan alamat LAN PC Anda dengan: set AGY_BRIDGE_HOST=0.0.0.0 ^&^& node "%~dp0agy-cloud-bridge.mjs"
  pause
)
