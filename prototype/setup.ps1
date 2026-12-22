# WasteTrack prototype setup (ASCII only). Log: setup_log.txt
$ErrorActionPreference = 'Continue'
Set-Location -Path $PSScriptRoot
$log = Join-Path $PSScriptRoot 'setup_log.txt'
"=== setup started $(Get-Date -Format s) ===" | Out-File -Encoding utf8 $log
function Log($m) { Write-Host $m; $m | Out-File -Append -Encoding utf8 $log }
function Run($label, [scriptblock]$cmd) {
  Log "--- $label ---"
  & $cmd 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log -Append | Out-Host
  Log "--- exit code: $LASTEXITCODE ---"
}
$flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
if (-not $flutter) { $flutter = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat' }
Log "flutter = $flutter"
if (-not (Test-Path $flutter)) { Log 'ERROR: flutter not found'; Read-Host 'Press Enter'; exit 1 }

Run 'flutter --version' { & $flutter --version }
if (-not (Test-Path 'android')) {
  Run 'flutter create' { & $flutter create --org th.ac.rmutl --project-name wastetrack_proto --platforms android . }
}
if (Test-Path 'test\widget_test.dart') { Remove-Item 'test\widget_test.dart'; Log 'removed test\widget_test.dart' }

$manifest = 'android\app\src\main\AndroidManifest.xml'
if (Test-Path $manifest) {
  $c = Get-Content $manifest -Raw
  if ($c -notmatch 'ACCESS_FINE_LOCATION') {
    $perm = '<uses-permission android:name="android.permission.INTERNET"/>' + "`r`n    " +
            '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>' + "`r`n    " +
            '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>' + "`r`n    "
    $c = $c -replace '(<application)', ($perm + '$1')
    [System.IO.File]::WriteAllText((Resolve-Path $manifest), $c)
    Log 'added location + internet permissions to AndroidManifest.xml'
  } else { Log 'permissions already present' }
} else { Log "ERROR: $manifest not found" }

Run 'flutter pub get' { & $flutter pub get }
Run 'flutter analyze' { & $flutter analyze --no-fatal-infos --no-fatal-warnings }
Run 'flutter test' { & $flutter test }
Run 'flutter devices' { & $flutter devices }
Log "=== setup finished $(Get-Date -Format s) ==="
Read-Host 'Setup finished. Press Enter to close'
