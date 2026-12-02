#Requires -Version 7.0
<#
Windows Docker Desktop 용 모델 복원(restore.sh models/hf 와 같은 규칙) — 검증을 통과한 것만 채택한다.

  공식 다운로드(ADR-0002: 운영 digest/revision 과 같을 때만 채택 — 학교 자산 반출 불필요):
    .\scripts\restore-models.ps1 -PullText -PullVision -PullHf
      -PullText    qwen3:14b            ← ollama 0.24.0  (MODEL_MANIFEST tag_digest bdbd181c…)
      -PullVision  qwen3-vl:4b-instruct ← ollama 0.40.11 (MODEL_MANIFEST tag_digest 84f7ed80…)
      -PullHf      intfloat/multilingual-e5-base @ 고정 revision (FastAPI 이미지 안 huggingface_hub)
    검증: ollama list ID = tag digest, 볼륨 안 모든 blob 의 실제 SHA-256 = 파일명, 로컬 manifest 의 config·레이어 = MODEL_MANIFEST,
          HF 는 파일별 sha256/git oid + refs/main = 고정 revision.
  백업 tar 복원(대체 경로 — ai07 반출 승인 후, 비어 있는 볼륨에만):
    .\scripts\restore-models.ps1 -VisionTar D:\sb-models\qwen3-vl-4b-instruct.tar -HfTar D:\sb-models\hf-e5-base.tar

볼륨 이름 = <프로젝트>_ollama_models / _ollama_vision_models / _hf_cache (기본 프로젝트 studybridge-portable)
#>
[CmdletBinding()]
param(
  [string]$VisionTar = '', [string]$HfTar = '', [string]$TextTar = '',
  [switch]$PullText, [switch]$PullVision, [switch]$PullHf,
  [string]$Project = 'studybridge-portable',
  [string]$FastapiImage = '',
  [int]$ReadyTimeoutSec = 120
)
$ErrorActionPreference = 'Stop'
$Portable = Split-Path -Parent $PSScriptRoot
$ManifestPath = Join-Path $Portable 'MODEL_MANIFEST.json'
$Manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json

function Get-ExampleValue([string]$key) {
  ((Get-Content (Join-Path $Portable '.env.example')) | Where-Object { $_ -like "$key=*" } | Select-Object -First 1) -replace "^$key=", ''
}
$Helper = Get-ExampleValue 'SB_OLLAMA_IMAGE'
$VisionImage = Get-ExampleValue 'SB_OLLAMA_VISION_IMAGE'
if (-not $FastapiImage) {
  $FastapiImage = '{0}/studybridge-fastapi:{1}' -f (Get-ExampleValue 'SB_REGISTRY_NAMESPACE'), (Get-ExampleValue 'SB_FASTAPI_TAG')
}

function Log($m) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) }
function Die($m) { Write-Host "ERROR $m" -ForegroundColor Red; exit 1 }
# 오프라인 패키지로 설치한 PC 에는 같은 이미지가 studybridge-offline/* 태그로만 있다(digest 참조는 다른 저장소 이름으로 해석되지 않음)
# → 그 태그가 로컬에 있으면 우선 사용: 인터넷·Docker Hub(개발자 개인 저장소 포함) 없이 동작
function Select-LocalImage([string]$offline, [string]$fallback) {
  docker image inspect $offline *> $null
  if ($LASTEXITCODE -eq 0) { return $offline } else { return $fallback }
}
$Helper = Select-LocalImage 'studybridge-offline/ollama:0.24.0' $Helper
$VisionImage = Select-LocalImage 'studybridge-offline/ollama:0.40.11' $VisionImage
if (-not $PSBoundParameters.ContainsKey('FastapiImage')) {
  $FastapiImage = Select-LocalImage ('studybridge-offline/fastapi:{0}' -f (Get-ExampleValue 'SB_FASTAPI_TAG')) $FastapiImage
}
Log "도우미 이미지: 텍스트=$Helper 비전=$VisionImage FastAPI=$FastapiImage"

function Assert-VolumeIdle([string]$volume) {
  # 실행 중인 스택의 Ollama 와 임시 컨테이너가 같은 모델 디렉터리에 동시에 쓰지 않게 한다
  $users = @(docker ps -q --filter "volume=$volume")
  if ($users.Count -gt 0) { Die "볼륨 $volume 을 쓰는 실행 중 컨테이너가 있다($($users -join ',')) — 스택을 멈춘 뒤 다시 실행" }
}

function Restore-Tar([string]$volume, [string]$tar, [string]$owner = '') {
  if (-not (Test-Path $tar)) { Die "파일 없음: $tar" }
  docker volume create $volume | Out-Null
  Assert-VolumeIdle $volume
  $first = docker run --rm -v "${volume}:/dst" --entrypoint sh $Helper -c 'ls -A /dst | head -1'
  if ($first) { Die "볼륨 $volume 이 비어 있지 않다 — 덮어쓰지 않는다" }
  $dir = Split-Path -Parent (Resolve-Path $tar); $name = Split-Path -Leaf $tar
  docker run --rm -v "${volume}:/dst" -v "${dir}:/in:ro" --entrypoint tar $Helper -C /dst -xf "/in/$name"
  if ($LASTEXITCODE -ne 0) { Die "압축 해제 실패: $tar" }
  if ($owner) {
    # FastAPI 는 비루트(uid 10001) — HF 캐시 갱신/잠금 파일을 쓸 수 있어야 한다
    docker run --rm -v "${volume}:/dst" --entrypoint chown $Helper -R $owner /dst
    if ($LASTEXITCODE -ne 0) { Die "소유자 변경 실패: $volume" }
  }
  Log "복원: $tar → $volume"
}

function Test-Blobs([string]$volume, [string]$image = $Helper) {
  # 블롭 파일명(sha256-<hex>) = 실제 SHA-256 인지 컨테이너 안에서 재계산
  docker run --rm -v "${volume}:/m:ro" --entrypoint sh $image -c 'bad=0; n=0; for f in $(find /m -path "*/blobs/sha256-*" -type f); do n=$((n+1)); w=${f##*/sha256-}; g=$(sha256sum "$f" | cut -d" " -f1); [ "$w" = "$g" ] || { echo "MISMATCH $f"; bad=1; }; done; echo "blobs=$n sha256 재계산 완료"; [ $n -gt 0 ] || bad=1; exit $bad'
  if ($LASTEXITCODE -ne 0) { Die "$volume 블롭 해시 불일치(또는 블롭 없음)" }
}

function Get-ModelSpec([string]$name) {
  $spec = $Manifest.ollama_models | Where-Object { $_.name -eq $name } | Select-Object -First 1
  if (-not $spec) { Die "MODEL_MANIFEST 에 $name 없음" }
  return $spec
}

function Test-ModelLayers([string]$volume, $spec, [string]$image = $Helper) {
  # 로컬 manifest 의 config·레이어(digest·크기)가 MODEL_MANIFEST(운영 ai07 실측)와 같은지
  $fam, $tag = $spec.name -split ':', 2
  $rel = "models/manifests/registry.ollama.ai/library/$fam/$tag"
  $json = docker run --rm -v "${volume}:/m:ro" --entrypoint cat $image "/m/$rel"
  if ($LASTEXITCODE -ne 0) { Die "manifest 없음: $rel" }
  $local = ($json -join "`n") | ConvertFrom-Json
  $have = @{}
  foreach ($l in $local.layers) { $have[$l.digest] = [int64]$l.size }
  $bad = [System.Collections.Generic.List[string]]::new()
  if ($local.config.digest -ne $spec.config_blob.digest) { $bad.Add("config $($local.config.digest) != $($spec.config_blob.digest)") }
  $expected = @($spec.layers | Where-Object { $_.mediaType -notlike '*manifest*' })   # manifest 사본 레이어는 Ollama 0.40 로컬 부가물
  foreach ($l in $expected) {
    if (-not $have.ContainsKey($l.digest)) { $bad.Add("레이어 없음 $($l.mediaType) $($l.digest)") }
    elseif ($have[$l.digest] -ne [int64]$l.size) { $bad.Add("크기 불일치 $($l.digest) $($have[$l.digest]) != $($l.size)") }
  }
  if ($bad.Count) { Die ("{0} 레이어 불일치: {1}" -f $spec.name, ($bad -join '; ')) }
  Log ("{0}: config + 레이어 {1}개 digest·크기 = MODEL_MANIFEST" -f $spec.name, $expected.Count)
}

function Wait-Ollama([string]$cid) {
  $deadline = (Get-Date).AddSeconds($ReadyTimeoutSec)
  while ((Get-Date) -lt $deadline) {
    docker exec $cid ollama list *> $null
    if ($LASTEXITCODE -eq 0) { return }
    Start-Sleep -Milliseconds 500
  }
  Die "임시 Ollama 가 ${ReadyTimeoutSec}초 안에 준비되지 않음"
}

function Invoke-OfficialPull([string]$volume, [string]$image, [string]$modelName) {
  $spec = Get-ModelSpec $modelName
  $want = $spec.tag_digest -replace '^sha256:', ''
  docker volume create $volume | Out-Null
  # 한 모델 디렉터리에 Ollama 서버를 둘 띄우지 않는다. 스택(install.ps1)의 Ollama 가 이미 이 볼륨을 쓰고 있으면
  # 그 컨테이너로 pull 한다(restore.sh --pull 의 compose exec 와 같은 방식). Ollama 가 아닌 컨테이너가 쓰면 중단.
  $users = @(docker ps -q --filter "volume=$volume")
  if ($users.Count -gt 1) { Die "볼륨 $volume 을 여러 컨테이너가 쓰고 있다($($users -join ',')) — 중단" }
  $own = $users.Count -eq 0
  if ($own) {
    # 임시 Ollama 서버로 pull (GPU 불필요, 추론 없음). 서빙과 같은 Ollama 버전으로 받는다.
    $cid = docker run -d --rm -v "${volume}:/root/.ollama" $image
    if ($LASTEXITCODE -ne 0 -or -not $cid) { Die "임시 Ollama 기동 실패: $image" }
  } else {
    $cid = $users[0]
    docker exec $cid ollama --version *> $null
    if ($LASTEXITCODE -ne 0) { Die "볼륨 $volume 을 쓰는 컨테이너($cid)가 Ollama 가 아니다 — 중단" }
    $running = docker inspect $cid --format '{{.Config.Image}}'
    if ($running -ne $image) { Write-Host "WARN 실행 중 Ollama 이미지($running)가 기대값($image)과 다르다" -ForegroundColor Yellow }
    Log "실행 중인 Ollama 컨테이너($($cid.Substring(0, 12)))로 pull — 임시 서버를 띄우지 않는다"
  }
  try {
    Wait-Ollama $cid
    docker exec $cid ollama pull $modelName
    if ($LASTEXITCODE -ne 0) { Die "pull 실패: $modelName" }
    $line = (docker exec $cid ollama list) | Where-Object { $_ -match "^$([regex]::Escape($modelName))\s" } | Select-Object -First 1
    $got = if ($line) { ($line -split '\s+')[1] } else { '' }
    if (-not $got -or -not $want.StartsWith($got)) {
      Die "$modelName digest 불일치: got=$got want=$($want.Substring(0, 12)) — 동일 모델로 간주하지 않음(ai07 블롭 백업 필요)"
    }
    Log "$modelName digest 일치 ($got = 운영 $($want.Substring(0, 12)))"
  } finally { if ($own) { docker stop $cid | Out-Null } }
  Test-Blobs $volume $image
  Test-ModelLayers $volume $spec $image
}

function Invoke-HfRestore([string]$volume, [switch]$Download) {
  docker image inspect $FastapiImage *> $null
  if ($LASTEXITCODE -ne 0) { Die "FastAPI 이미지 없음: $FastapiImage (빌드 또는 pull 먼저)" }
  docker volume create $volume | Out-Null
  # FastAPI 가 이 캐시를 쓰는 중이어도 된다: huggingface_hub 는 blob 마다 파일 잠금 + .incomplete → rename 으로 쓴다.
  $lib = Join-Path $PSScriptRoot 'lib'
  $a = @('run', '--rm', '-v', "${volume}:/models/hf", '-v', "${lib}:/sb/lib:ro", '-v', "${ManifestPath}:/sb/MODEL_MANIFEST.json:ro",
         '-e', 'HF_HOME=/models/hf', '--entrypoint', 'python', $FastapiImage,
         '-I', '/sb/lib/hf_restore.py', '--manifest', '/sb/MODEL_MANIFEST.json', '--hf-home', '/models/hf')
  if ($Download) { $a += '--download' }
  docker @a
  if ($LASTEXITCODE -ne 0) { Die "HF 모델 $(if ($Download) { '다운로드/' })검증 실패" }
}

if (-not ($VisionTar -or $HfTar -or $TextTar -or $PullText -or $PullVision -or $PullHf)) {
  Die '할 일이 없다: -PullText / -PullVision / -PullHf 또는 -TextTar / -VisionTar / -HfTar'
}

if ($VisionTar) { Restore-Tar "${Project}_ollama_vision_models" $VisionTar; Test-Blobs "${Project}_ollama_vision_models"; Test-ModelLayers "${Project}_ollama_vision_models" (Get-ModelSpec 'qwen3-vl:4b-instruct') }
if ($TextTar)   { Restore-Tar "${Project}_ollama_models" $TextTar; Test-Blobs "${Project}_ollama_models"; Test-ModelLayers "${Project}_ollama_models" (Get-ModelSpec 'qwen3:14b') }
if ($HfTar)     { Restore-Tar "${Project}_hf_cache" $HfTar '10001:10001'; Invoke-HfRestore "${Project}_hf_cache" }

if ($PullText)   { Invoke-OfficialPull "${Project}_ollama_models" $Helper 'qwen3:14b' }
if ($PullVision) { Invoke-OfficialPull "${Project}_ollama_vision_models" $VisionImage 'qwen3-vl:4b-instruct' }
if ($PullHf)     { Invoke-HfRestore "${Project}_hf_cache" -Download }

Log '완료. 확인: bash scripts/verify.sh models (또는 install.ps1 후 docker compose exec ollama ollama list)'
