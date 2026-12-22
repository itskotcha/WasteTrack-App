# WasteTrack: build and run on the Android phone connected by USB (ASCII only).
# Steps: copy project to %USERPROFILE%\wt_build -> pub get -> analyze -> test -> flutter run
# Log file: run_log_HHmmss.txt next to this script.
$src = $PSScriptRoot
$log = Join-Path $src ("run_log_" + (Get-Date -Format 'HHmmss') + ".txt")
$dst = Join-Path $env:USERPROFILE 'wt_build'
$flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
if (-not $flutter) { $flutter = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat' }
function L($cmd) { & $cmd 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log -Append }
function H($m) { "=== $m ===" | Tee-Object -FilePath $log -Append }

"=== run started $(Get-Date -Format s) ===" | Out-File -Encoding utf8 $log
robocopy $src $dst /MIR /XD build .dart_tool .idea prototype .git /XF run_log*.txt /NFL /NDL /NJH /NP | Out-Null
Set-Location $dst
H "build dir: $(Get-Location)"

H 'pub get'
L { & $flutter pub get }
Copy-Item (Join-Path $dst 'pubspec.lock') (Join-Path $src 'pubspec.lock') -Force

H 'analyze'
L { & $flutter analyze }
H 'test'
L { & $flutter test }

H 'devices'
$dev = $null
try {
  $json = (& $flutter devices --machine 2>$null) -join "`n"
  $list = $json | ConvertFrom-Json
  $dev = ($list | Where-Object { $_.targetPlatform -like 'android*' } | Select-Object -First 1).id
} catch { }
if (-not $dev) { $dev = 'c948cd80' }
H "device: $dev"

$runArgs = @('run')
if ($dev) { $runArgs += @('-d', $dev) }
if (Test-Path (Join-Path $dst 'env.json')) { $runArgs += '--dart-define-from-file=env.json' }
H "flutter $($runArgs -join ' ')"
L { & $flutter @runArgs }
"=== run ended $(Get-Date -Format s) ===" | Out-File -Append -Encoding utf8 $log
Read-Host 'Press Enter to close'
