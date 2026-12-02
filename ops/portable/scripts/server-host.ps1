#Requires -Version 5.1
<#
StudyBridge Portable — 서버 주소 감지·변경(detect | show | set auto|<IP>) — 인증서·presigned 주소 자동 반영
  .\scripts\server-host.ps1 [인자...]
Windows 에서 같은 이름의 scripts/server-host.sh 를 Git for Windows 의 bash 로 실행한다(동작·안전 규칙은 .sh 와 동일).
WSL 의 bash(C:\Windows\System32\bash.exe)는 Docker 컨텍스트가 달라 쓰지 않는다.
#>
$ErrorActionPreference = 'Stop'
$sh = Join-Path $PSScriptRoot 'server-host.sh'
$candidates = @(
  (Join-Path $env:ProgramFiles 'Git\bin\bash.exe'),
  (Join-Path ${env:ProgramFiles(x86)} 'Git\bin\bash.exe'),
  (Join-Path $env:LOCALAPPDATA 'Programs\Git\bin\bash.exe')
)
$bash = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $bash) {
  $cmd = Get-Command bash.exe -ErrorAction SilentlyContinue | Where-Object { $_.Source -notmatch 'System32' } | Select-Object -First 1
  if ($cmd) { $bash = $cmd.Source }
}
if (-not $bash) {
  Write-Host 'ERROR Git for Windows(bash) 가 필요하다 — https://git-scm.com/download/win 설치 후 다시 실행' -ForegroundColor Red
  exit 1
}
& $bash $sh @args
exit $LASTEXITCODE
