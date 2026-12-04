@echo off
rem use Chrome or Edge to open the website
set "PAGE=%~dp0ui\index.html"
where chrome >nul 2>nul && (start "" chrome "%PAGE%" & exit /b)
if exist "%ProgramFiles%\Google\Chrome\Application\chrome.exe" (start "" "%ProgramFiles%\Google\Chrome\Application\chrome.exe" "%PAGE%" & exit /b)
if exist "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" (start "" "%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe" "%PAGE%" & exit /b)
start "" msedge "%PAGE%"
