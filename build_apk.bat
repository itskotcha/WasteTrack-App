@echo off
cd /d "%~dp0"
where flutter >nul 2>nul && (set FL=flutter) || (set FL=%USERPROFILE%\flutter\bin\flutter.bat)
if exist env.json (
  call %FL% build apk --release --dart-define-from-file=env.json
) else (
  call %FL% build apk --release
)
echo APK: build\app\outputs\flutter-apk\app-release.apk
pause
