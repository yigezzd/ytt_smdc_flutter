@echo off
rem One-click publish: push code to GitHub and trigger the TestFlight build.
rem Double-click this file. The real logic lives in publish_testflight.ps1
title Publish to TestFlight

cd /d "%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0publish_testflight.ps1" %*

echo.
pause
