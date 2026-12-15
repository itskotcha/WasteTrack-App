@echo off
cd /d "%~dp0"
where flutter >nul 2>nul && (set FL=flutter) || (set FL=%USERPROFILE%\flutter\bin\flutter.bat)
call %FL% build apk --debug --dart-define-from-file=env.json
echo APK: build\app\outputs\flutter-apk\app-debug.apk
pause
