#Requires -Version 5.1
<#
배포할 Android APK 교체 — 이 서버 주소·CA 로 다시 빌드한 APK 를 app 컨테이너(다운로드)와 Spring(/api/app/version)에 게시한다.
  .\scripts\update-apk.ps1 -Apk C:\path\StudyBridge-portable.apk -VersionCode 2 -VersionName 1.1 [-BuildInfo C:\path\build-info.json] [-Notes '변경 내용']
VersionName 은 숫자.숫자[.숫자](서버 검증 규칙). 패키지 이름은 kr.co.studybridge.app.portable 이어야 한다(.env ANDROID_RELEASE_PACKAGE_NAME).
#>
param([Parameter(Mandatory = $true)][string]$Apk, [Parameter(Mandatory = $true)][int]$VersionCode,
      [Parameter(Mandatory = $true)][ValidatePattern('^\d+\.\d+(\.\d+)?$')][string]$VersionName, [string]$BuildInfo = '', [string]$Notes = '')
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\common.ps1')
if (-not (Test-Path $Apk)) { Stop-Sb "APK 없음: $Apk" }
$rel = Join-Path $SbRoot 'app\release'
Get-ChildItem $rel -Filter 'StudyBridge-*.apk' | Remove-Item -Force
Copy-Item $Apk (Join-Path $rel 'StudyBridge-latest.apk') -Force
Copy-Item $Apk (Join-Path $rel "StudyBridge-$VersionName.apk") -Force
if ($BuildInfo) { Copy-Item $BuildInfo (Join-Path $rel 'build-info.json') -Force }
$f = Get-Item (Join-Path $rel 'StudyBridge-latest.apk')
$sha = (Get-FileHash $f.FullName -Algorithm SHA256).Hash.ToLower()
$meta = [ordered]@{
  platform = 'android'; packageName = 'kr.co.studybridge.app.portable'; versionCode = $VersionCode; versionName = $VersionName
  downloadUrl = '/downloads/android/StudyBridge-latest.apk'; versionedDownloadUrl = "/downloads/android/StudyBridge-$VersionName.apk"
  releaseDate = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz'); releaseNotes = @($(if ($Notes) { $Notes } else { '서버 주소·인증서에 맞춘 재빌드' }))
  forceUpdate = $false; minimumSupportedVersionCode = 1; sha256 = $sha; fileSize = $f.Length
}
[IO.File]::WriteAllText((Join-Path $rel 'version.json'), ($meta | ConvertTo-Json -Depth 4), $Utf8NoBom)
$sums = Get-ChildItem $rel -File | Where-Object Name -notin @('SHA256SUMS') | ForEach-Object { "$((Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower())  $($_.Name)" }
[IO.File]::WriteAllText((Join-Path $rel 'SHA256SUMS'), (($sums -join "`n") + "`n"), $Utf8NoBom)
Write-Sb "app\release 갱신: $VersionName (versionCode $VersionCode) sha256 $sha"
Invoke-SbCompose up -d --force-recreate --no-deps minio-init
Write-Sb '게시 완료 — /api/app/version 은 최대 30초 캐시 후 새 버전을 보여 준다' 'Green'
