$log = Join-Path $PSScriptRoot 'diag_log.txt'
Set-Location (Join-Path $env:USERPROFILE 'wt_build\android')
"=== diag $(Get-Date -Format s) ===" | Out-File -Encoding utf8 $log
& .\gradlew.bat :app:mergeDebugJavaResource --stacktrace 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log -Append
& java -version 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log -Append
"=== end ===" | Out-File -Append -Encoding utf8 $log
