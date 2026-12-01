@echo off
rem ==========================================================================
rem  Despierta la API en Render y revisa produccion antes de presentar.
rem  Uso (CMD):  scripts\despertar.bat
rem  Correrlo 10 minutos antes. Render (plan gratis) tarda hasta 1 minuto en
rem  despertar y se duerme otra vez tras 15 minutos sin visitas.
rem ==========================================================================
setlocal EnableDelayedExpansion
chcp 65001 >nul

set "API=https://proyecto-final-atletico-sucre.onrender.com"
set "WEB=https://proyecto-final-atletico-sucre.vercel.app"
set /a INTENTOS=24
set /a ESPERA=5
set /a FALLAS=0

where curl >nul 2>nul
if errorlevel 1 (
  echo [ERROR] No se encontro curl. Windows 10 y 11 lo traen; actualiza Windows.
  exit /b 1
)

echo.
echo  Club Atletico Sucre - revision de produccion
echo  -------------------------------------------
echo.

rem ---------- 1. Despertar la API y esperar a que /health responda 200
echo [1/4] Despertando la API en Render (puede tardar hasta 2 minutos)...
set "CODIGO=000"
for /l %%i in (1,1,%INTENTOS%) do (
  if not "!CODIGO!"=="200" (
    for /f %%c in ('curl -s -o nul -w "%%{http_code}" --max-time 60 "%API%/health"') do set "CODIGO=%%c"
    if "!CODIGO!"=="200" (
      echo       OK    /health respondio 200 ^(intento %%i^)
    ) else (
      echo       ...   intento %%i: respuesta !CODIGO!, espero %ESPERA% s
      timeout /t %ESPERA% /nobreak >nul
    )
  )
)
if not "!CODIGO!"=="200" (
  echo       ERROR La API no desperto. Revisa https://dashboard.render.com ^(Logs^).
  set /a FALLAS+=1
)

rem ---------- 2. La API llega a la base de datos (Supabase)
echo [2/4] Comprobando /public/categories ^(lee la base de datos en Supabase^)...
set "CUERPO=%TEMP%\atletico-categorias.json"
for /f %%c in ('curl -s -o "%CUERPO%" -w "%%{http_code}" --max-time 60 "%API%/public/categories"') do set "CODIGO=%%c"
findstr /c:"\"name\"" "%CUERPO%" >nul 2>nul
if "!CODIGO!"=="200" if not errorlevel 1 (
  echo       OK    la API devolvio las categorias desde Supabase
  goto web
)
echo       ERROR respuesta !CODIGO!. Revisa DATABASE_URL en Render y que el proyecto de Supabase no este pausado.
set /a FALLAS+=1

:web
rem ---------- 3. El sitio en Vercel
echo [3/4] Comprobando el sitio en Vercel...
for /f %%c in ('curl -s -o nul -w "%%{http_code}" --max-time 30 "%WEB%/"') do set "CODIGO=%%c"
if "!CODIGO!"=="200" (
  echo       OK    %WEB% respondio 200
) else (
  echo       ERROR el sitio respondio !CODIGO!. Revisa https://vercel.com ^(Deployments^).
  set /a FALLAS+=1
)

rem ---------- 4. Una ruta interna del SPA (no debe dar 404 al recargar)
echo [4/4] Comprobando una ruta interna del sitio ^(/ingresar^)...
for /f %%c in ('curl -s -o nul -w "%%{http_code}" --max-time 30 "%WEB%/ingresar"') do set "CODIGO=%%c"
if "!CODIGO!"=="200" (
  echo       OK    /ingresar respondio 200
) else (
  echo       ERROR /ingresar respondio !CODIGO!. Revisa el rewrite de frontend\vercel.json.
  set /a FALLAS+=1
)

del "%CUERPO%" >nul 2>nul
echo.
if !FALLAS! equ 0 (
  echo  TODO OK. Abre el sitio y dejalo abierto para que Render no se duerma:
  echo  %WEB%
  if not defined NO_ABRIR start "" "%WEB%"
  exit /b 0
)
echo  !FALLAS! paso^(s^) con ERROR. Plan B: docs\SUSTENTACION.md, seccion "Plan B".
exit /b 1
