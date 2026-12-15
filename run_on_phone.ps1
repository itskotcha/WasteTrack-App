$src = $PSScriptRoot
$log = Join-Path $src ("run_log_" + (Get-Date -Format 'HHmmss') + ".txt")
$dst = Join-Path $env:USERPROFILE 'wt_build'
$flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
if (-not $flutter) { $flutter = Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat' }
function L($cmd) { & $cmd 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log -Append }
"=== run started $(Get-Date -Format s) ===" | Out-File -Encoding utf8 $log
robocopy $src $dst /MIR /XD build .dart_tool .idea /XF run_log*.txt diag_log.txt /NFL /NDL /NJH /NP | Out-Null
Set-Location $dst
"build dir: $(Get-Location)" | Out-File -Append -Encoding utf8 $log
L { & $flutter pub get }
"=== analyze ===" | Out-File -Append -Encoding utf8 $log
L { & $flutter analyze }
"=== test ===" | Out-File -Append -Encoding utf8 $log
L { & $flutter test }
"=== flutter run ===" | Out-File -Append -Encoding utf8 $log
L { & $flutter run -d c948cd80 --dart-define-from-file=env.json }
"=== run ended $(Get-Date -Format s) ===" | Out-File -Append -Encoding utf8 $log
Read-Host 'Press Enter to close'
