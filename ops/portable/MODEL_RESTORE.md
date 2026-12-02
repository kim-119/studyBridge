# Ollama 모델(qwen3:14b · qwen3-vl:4b-instruct) 상태와 복원

## 0. 신규 실습 PC 에서 모델 자동 설치(요약)
설치(`install`)를 마친 뒤 `ops/portable` 에서 실행한다. **계정·토큰 불필요**(공식 Ollama 레지스트리·Hugging Face 공개 모델). 받은 모델은 운영 digest(`MODEL_MANIFEST.json`)와 같을 때만 채택한다.

| 경우 | Windows (PowerShell) | Linux (bash) |
|---|---|---|
| 인터넷 있음 — 공식 다운로드 + digest 검증 | `.\scripts\restore-models.ps1 -PullText -PullVision -PullHf` | `scripts/restore.sh models --pull`<br>`scripts/restore.sh hf --pull` |
| 인터넷 없음 — 모델 백업에서 복원 | `.\scripts\restore-models.ps1 -TextTar <백업>\ollama-models.tar -VisionTar <백업>\ollama-vision-models.tar -HfTar <백업>\hf-cache.tar` | `scripts/restore.sh models <백업폴더>`<br>`scripts/restore.sh hf <백업폴더>` |
| 모델이 있는 PC 에서 백업 만들기(다른 PC 배포용) | `.\scripts\backup.ps1 models --from-volumes`<br>`.\scripts\backup.ps1 hf --from-volumes` | `scripts/backup.sh models --from-volumes`<br>`scripts/backup.sh hf --from-volumes` |
| 확인(추론 없음) | `bash scripts/verify.sh models`, `.\scripts\healthcheck.ps1` | `scripts/verify.sh models`, `scripts/healthcheck.sh` |

* `install ... -PullModels`(`--pull-models`)도 두 모델을 받지만 digest 검증은 위 스크립트 쪽이 엄격하다 — 위 표를 권장.
* 오프라인 패키지로 설치한 PC 에서도 동작한다: 스크립트가 로컬의 `studybridge-offline/*` 이미지(Ollama·FastAPI)를 우선 사용해 Docker Hub 에 접속하지 않는다(2026-12-01 수정, 가짜 백업으로 경로 검증 S15-01~04).
* **모델 설치 후 재시작·설정 변경 불필요**: FastAPI 는 요청마다 `OLLAMA_MODEL=qwen3:14b`·`VISION_MODEL=qwen3-vl:4b-instruct` 로 Ollama 를 호출하고, 헬스체크는 `ollama show` 로 확인하므로 설치 즉시 "모델 설치됨"으로 바뀐다. 모델이 없을 때도 일반 기능은 정상(API 25 PASS, S11-04).
* 필요 하드웨어: qwen3:14b 는 16GB 이상 GPU 권장(§4). 이 PC(8GB)에서는 다운로드·추론을 하지 않았다.

## 1. 현재 상태(2026-12-01, 이 PC 실측 — 추론·`ollama run`·모델 pull 없이 확인)

| 항목 | 결과 | 증빙 |
|---|---|---|
| Compose 에 Ollama 서비스 정의 | `ollama`(텍스트), `ollama-vision`(비전) | P2-01 |
| Ollama 실행 이미지(로컬) | `ollama/ollama:0.24.0@sha256:a6149234…`(10.6GB), `ollama/ollama:0.40.11@sha256:dea72d1e…`(3.37GB) — Docker Hub 공개 이미지 | P2-02, P2-04 |
| 컨테이너 실행 | 둘 다 running/healthy, `ollama --version` = 0.24.0 / 0.40.11 | P2-10, P2-11 |
| **qwen3:14b 설치** | **없음** — `ollama list` 비어 있음, `ollama show qwen3:14b` → `model 'qwen3:14b' not found` | P2-11 |
| **qwen3-vl:4b-instruct 설치** | **없음** — 같은 방식으로 확인 | P2-11 |
| 저장 경로·볼륨 | `/root/.ollama/models` ← named volume `studybridge-portable_ollama_models` / `_ollama_vision_models`(현재 32KB, 가중치 없음) | P2-12 |
| 재생성 후 유지 구조 | `compose down`(볼륨 유지) → `up` 후 같은 볼륨 재연결 확인 → 가중치를 넣으면 컨테이너 재생성과 무관하게 유지 | P5-20 |
| FastAPI → Ollama | `OLLAMA_BASE_URL=http://ollama:11434`, `VISION_OLLAMA_BASE_URL=http://ollama-vision:11434`, FastAPI 컨테이너 안에서 `/api/version`·`/api/tags` 200 | P2-14 |
| `OLLAMA_MODEL` | `qwen3:14b`(primary·secondary 둘 다), `VISION_MODEL=qwen3-vl:4b-instruct` | P2-14 |
| GPU 패스스루 | `DeviceRequests=[nvidia, gpu]`, 기동 로그 `library=CUDA compute=8.6 RTX 3050 total=8.0 GiB` | P2-13 |

**누락 원인**: 이 PC 의 portable 모델 볼륨 5개는 이전 세션(2026-12-01 12:40, 로그 `windows-validation-20261201/logs/S20c-volumes-rm.log`)에서 **사용자 승인으로 명시 삭제**됐다.
현재 어떤 볼륨에도 qwen3:14b 가 없다(별도 프로젝트 볼륨 `studybridge_ollama_data` 에는 qwen3:4b 만 — 읽기 전용 확인, 사용 안 함).
지시에 따라 이 PC 에서 대용량 모델을 내려받지 않았다.

## 1-1. 공식 레지스트리 메타데이터(2026-12-01 S6-01 — manifest·config·license 만 조회, 가중치 미다운로드)
| 모델 | manifest digest(모델 ID) | 형식·파라미터·양자화 | 용량 | 라이선스 |
|---|---|---|---|---|
| qwen3:14b | `sha256:bdbd181c33f2ed1b31c972991882db3cf4d192569092138a7d29e973cd9debe8`(운영 기록과 동일) | GGUF, qwen3, 14.8B, **Q4_K_M** | 9,276,184,896 B(+template·params·license) = 9.28 GB | Apache-2.0(재배포 가능 — 라이선스 고지 포함) |
| qwen3-vl:4b-instruct | `sha256:84f7ed8042fa7cdbd902f7dcb7d0370e032095047cc3244179f263b77b5bc318`(운영 기록과 동일) | GGUF, qwen3vl, 4.0B, **Q4_K_M** | 모델 2.50 GB + projector 0.84 GB = 3.34 GB | Apache-2.0 |

**ai07 원본 확인·백업: BLOCKED** — 이 세션에 승인된 접근 경로(호스트·키)가 없고 운영 서버 작업은 별도 승인 대상이다.
승인 후 절차: HANDOFF_WINDOWS.md §3(EC2 경유 스트림 tar) 또는 ai07 에서 `scripts/backup.sh models --from-host <텍스트 모델 경로> <비전 모델 경로>` → SHA256SUMS → 새 서버 `restore.sh models <백업>`(blob 파일명=SHA-256 재검증).

## 2. 배포 구성요소 구분

| 구성요소 | 어디에 있나 | 이미지 백업(`images/`)에 포함? |
|---|---|---|
| Ollama 실행 프로그램 | Docker 이미지(`ollama/ollama:*`) | **예**(`studybridge-offline/ollama:0.24.0`, `:0.40.11`) |
| qwen3:14b 가중치(≈9.3GB, digest `bdbd181c…`) | Docker **볼륨** `*_ollama_models` | **아니오** — 이미지 안에 모델 없음 |
| qwen3-vl:4b-instruct(≈3.3GB, `84f7ed80…`) | 볼륨 `*_ollama_vision_models` | 아니오 |
| 임베딩 intfloat/multilingual-e5-base(≈1.1GB) | 볼륨 `*_hf_cache`(첫 사용 시 HF 허브에서 받음) | 아니오 |

새 PC 에서 `start` 만으로는 모델이 **자동으로 준비되지 않는다**(헬스체크가 WARN 으로 알림, 학습메이트 AI 답변만 불가).

## 3. 복원 방법

### 온라인(인터넷 가능) — 공식 레지스트리 + digest 검증
```bash
scripts/restore.sh models --pull      # 공식 Ollama 레지스트리 pull 후 MODEL_MANIFEST.json 의 manifest digest + blob sha256 검증(ADR-0002)
scripts/restore.sh hf --pull          # 임베딩 모델 고정 revision
# Windows: .\scripts\restore-models.ps1 -PullText   (또는 install.ps1 -PullModels)
```

### 오프라인 — 백업 볼륨/가중치 복원
```bash
# (모델이 있는 서버에서) 백업 만들기 — 읽기 전용
scripts/backup.sh models --from-volumes      # → backups/<시각>/ollama-models.tar, ollama-vision-models.tar + SHA256SUMS
scripts/backup.sh hf --from-volumes
# (새 서버에서) 비어 있는 볼륨에만 복원 + blob sha256 재검증
scripts/restore.sh models <백업폴더>
scripts/restore.sh hf <백업폴더>
# Windows: .\scripts\restore-models.ps1 -VisionTar <tar> -HfTar <tar> [-PullText]
```
학교 ai07 의 원본 가중치를 반출하는 절차는 HANDOFF_WINDOWS.md §3(승인 필요).

### 확인(추론 없음)
```bash
docker compose exec ollama ollama list
docker compose exec ollama ollama show qwen3:14b      # 이름·파라미터 수·양자화 방식 — 이번 PC 는 미설치라 미확인(설치 후 실측값을 기록)
scripts/verify.sh models                              # MODEL_MANIFEST.json digest 대조
scripts/healthcheck.sh                                # "모델 설치됨" OK 로 바뀌어야 함
```
`ollama ps` 가 비어 있는 것은 "메모리에 적재되지 않음"일 뿐 미설치를 뜻하지 않는다.

## 4. 하드웨어 주의
qwen3:14b(≈9.3GB)는 8GB GPU(RTX 3050)에 다 올라가지 않아 일부 CPU 오프로딩·매우 느린 응답이 예상된다. 운영 ai07 은 16GB(RTX 5070 Ti).
실사용 추론은 16GB 이상 GPU 서버에서 검증할 것(이번 PC 에서는 실행 금지 — NOT TESTED).
