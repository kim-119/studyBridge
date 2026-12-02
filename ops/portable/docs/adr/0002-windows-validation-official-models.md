# ADR-0002: Windows 실검증 — 모델 공식 다운로드 우선, 스크립트 이식성(BOM·LF), 테스트 DB AI 스키마, FastAPI 이미지 이관

**Date**: 2026-12-01
**Status**: 결정별 표기. 2026-12-01 사용자 지시로 범위 축소 — 이번 이관 산출물은 FastAPI 이미지만(D1·D2·D5·D6 의 모델/스택 실행 검증은 중단, NOT TESTED)
**Status 원문**: 결정별 표기 — 사용자 지시로 확정된 항목은 `accepted`, Claude 제안은 `proposed`(사용자 검토 대기)
**Deciders**: 사용자(kimdohyen), Claude Code(Windows 세션)
**Supersedes**: ADR-0001 #9(qwen3-vl 블롭 백업 기본) — 아래 D1

## Context

Windows PC(RTX 3050 8GB, Docker Desktop WSL2 VM 7.47GiB, PowerShell 7.7.0 MSIX)에서 Phase 5~8 을 실제 실행하며 다음이 드러났다.
(1) 사용자가 "공식 레지스트리와 운영 digest 가 같으면 공식 다운로드 우선"을 지시했다. (2) ko-KR Windows PowerShell 5.1 이
BOM 없는 UTF-8 `.ps1` 을 CP949 로 읽어 `#Requires` 안내 대신 파서 오류를 낸다. (3) Git for Windows 기본 `core.autocrlf=true`
클론에서 `ops/portable` 전체가 CRLF 로 체크아웃돼 `.sh`/컨테이너 마운트 스크립트가 깨진다. (4) 사용자 실행 순서(install.ps1 →
restore-models.ps1)에서 기존 가드가 "볼륨 사용 중"으로 복원을 거부했다.

## Decision

| # | 결정 | 상태 | 근거·검증 |
|---|---|---|---|
| D1 | Ollama 모델 2종은 **공식 레지스트리 pull 우선**. 채택 조건: registry manifest 바이트의 sha256 = MODEL_MANIFEST `tag_digest`, pull 후 `ollama list` ID, 볼륨 안 모든 blob 실제 sha256 = 파일명, 로컬 manifest config·레이어(digest·크기) = MODEL_MANIFEST. 하나라도 다르면 불채택 → ai07 블롭 백업(반출 승인 필요) | accepted (사용자 지시) | 2026-12-01 HTTP 조회: qwen3:14b `bdbd181c…`, qwen3-vl:4b-instruct `84f7ed80…` 모두 운영과 동일, 레이어 전부 동일 |
| D2 | HF `intfloat/multilingual-e5-base` 는 **허브에서 고정 revision `d1287505…` 의 10개 파일만** 받고, 파일별 LFS sha256 / git blob sha1 을 MODEL_MANIFEST `files` 와 오프라인 대조, `refs/main` 을 고정 revision 으로 기록(`scripts/lib/hf_restore.py`, .ps1·.sh 공용) | accepted (D1 과 같은 지시 적용) | 허브 main = 고정 revision(2026-12-01), 라이선스 MIT. 단위 테스트 7개(변조·누락·refs 불일치 거부) |
| D3 | 모든 `.ps1` 은 **UTF-8 BOM** 으로 저장(중복 BOM 금지) | proposed | 5.1 파서 오류 32/3건 → 0건. 정적 테스트 2개(BOM, 5.1 파싱) |
| D4 | 저장소가 **LF 를 강제**: 루트 `.gitattributes`(`*.sh text eol=lf`), `ops/portable/.gitattributes`(`* text=auto eol=lf`) | proposed | 새 클론 실측 전부 `w/crlf` → 적용 후 `w/lf`. 정적 테스트 2개 |
| D5 | `restore-models.ps1` 은 대상 볼륨을 **실행 중 Ollama 가 쓰고 있으면 그 컨테이너로 pull**(한 디렉터리에 Ollama 서버 2개 금지), Ollama 가 아닌 컨테이너가 쓰면 중단. HF 캐시는 사용 중에도 다운로드 허용(huggingface_hub 파일 잠금·원자적 rename) | proposed | restore.sh `--pull`(compose exec)과 같은 방식. 정적 테스트 |
| D7 | localdb(테스트 DB) 모드는 `db/initdb/10-ai-schema.sql` 로 **vector 확장 + `rag.document_chunk`** 를 새 볼륨 최초 기동 시 만든다. 컬럼은 `pgvector_service.py` 가 읽고 쓰는 것만(정적 테스트가 코드와 대조). `ai.*` 학습 테이블은 asyncpg 경로(운영 ai07 도 미설치로 비활성)라 만들지 않는다 | proposed | 빈 테스트 DB 실측: RAG 호출이 `vector type not found in the database` 로 전부 실패(RED) → 적용 후 검색 성공(GREEN), 2회 적용 멱등. 운영 DDL 은 저장소에 없음 → 정확한 일치가 필요하면 RDS 읽기 전용 `pg_dump --schema-only -n rag` 로 교체 |
| D8 | FastAPI 이미지 `4db38372` 는 **운영 동일 버전 그대로** push 한다(취약점 기준선 C24/H171 을 FASTAPI_IMAGE.md §5 에 기록). 보안 갱신판은 별도 태그(예: `4db38372-sec1`: 베이스 `python:3.12.x-slim-bookworm` 최신 패치 + pillow/certifi/anyio/sentence-transformers 상향)로 만들고, 재검증 후에만 운영 후보로 쓴다 | proposed(사용자 결정 대기) | docker scout 2026-12-01. 베이스(2024-05)가 C14/H87. pillow 12→13 은 메이저 상향이라 회귀 위험 — 운영 동일 이미지를 기준점으로 남기는 것이 이관 목적에 맞다 |
| D9 | 이미지는 **LF 소스에서만** 빌드한다(루트 `.gitattributes` 에 `fastapi/** text=auto eol=lf`) | proposed | autocrlf=true 클론 빌드에서 `/app` 385/406 CRLF → 수정 후 407/407 이 git 4db38372 와 바이트 일치. 정적 테스트 `SourceLineEndings` |
| D10 | push 전 비밀 스캔은 평탄화(`docker export`) + **레이어별(`docker save`, whiteout 포함)** 둘 다 | proposed | 평탄화만 보면 아래 레이어에서 지운 비밀이 보이지 않지만 push 시 그대로 올라간다. 합성 이미지 단위 테스트로 증명 |
| D6 | RTX 3050 8GB 에서는 **원본 모델 구성(qwen3:14b + qwen3-vl:4b) 그대로** 검증하고 경량 모델로 바꾸지 않는다. 8GB 를 넘는 부분은 Ollama 부분 CPU offload, 두 모델 동시 상주는 AI Gateway swap 에 맡긴다. 실측은 WINDOWS_GPU_COMPATIBILITY.md | proposed | 사용자 지시 "경량 모델 성공을 원본 검증 성공으로 보고하지 마라" |

## Alternatives Considered

### A1: ai07 블롭 백업을 기본으로 유지(ADR-0001 #9)
- **Pros**: 운영 디스크의 실제 파일 그대로
- **Cons**: 학교 자산 반출 승인·EC2 경유 전송(3.34GB+1.4GB) 필요, Windows 에서 미검증 중첩 ssh 인용
- **Why not**: 레지스트리 바이트가 운영과 동일함을 digest 로 증명할 수 있으므로 반출이 불필요. 불일치 시 대체 경로로만 남긴다

### A2: HF 는 `revision="main"` 으로 받기
- **Pros**: 단순
- **Cons**: 허브 main 이 바뀌면 다른 가중치가 조용히 들어온다
- **Why not**: 재현성 목표 위배. 고정 커밋 + 파일별 digest 로만 채택

### A3: `.ps1` 을 ASCII 전용으로 다시 쓰기 / 5.1 지원 포기 문구만 추가
- **Why not**: 한글 안내문이 운영 문서의 일부이고, BOM 3바이트로 5.1·7 모두 해결된다

### A4: README 에 "core.autocrlf=false 로 클론" 안내만 유지
- **Why not**: 사용자 PC 의 시스템 git 설정(`C:/Program Files/Git/etc/gitconfig`)이 true 라 실제로 재발했다. 저장소 속성이 설정보다 우선한다

### A5: 8GB GPU 용 경량 모델(qwen3:8b 등)로 교체
- **Why not**: 운영과 다른 모델이 되어 이관 검증 의미가 사라진다. 필요하면 별도 overlay 로 "경량 테스트 구성"을 분리하고 결과를 원본과 섞지 않는다

## Consequences

### Positive
- 모델 이관에 학교 자산 반출이 필요 없다(digest 일치 동안)
- 사용자 git 설정·PowerShell 판(5.1/7)과 무관하게 스크립트가 같은 바이트로 동작
- install → restore, restore → install 어느 순서든 같은 결과

### Negative
- 공식 레지스트리/허브가 해당 digest/revision 을 내리면 백업 경로(반출 승인)가 필요해진다
- `.gitattributes` 도입 후 기존 CRLF 클론은 재체크아웃이 필요하다(WINDOWS_INSTALL_GUIDE 참고)

- localdb initdb 로 `rag` 스키마가 먼저 생기므로, 같은 볼륨에 운영 덤프를 `restore.sh db` 로 넣으면 `rag` 객체가 이미 있다는 pg_restore 경고가 난다(데이터 COPY 는 컬럼이 같으면 진행). 운영 덤프 복원은 이번 검증 범위 밖(NOT TESTED). → 후속(local-main `e52a0e11`, 2026-12-02): 새 설치 DB 복원 시 rag·ai 스키마를 먼저 비워 이 경고를 없앴다(합성 덤프로 V36 PASS)

### Risks
- 기존 앱 결함(이관과 무관, 운영 동일): `search_similar_chunks/search_candidate_chunks(material_id=None)` 은 psycopg3 에서 `could not determine data type of parameter $2` 로 실패한다. `rag_pipeline` 은 근거 없음으로 진행, `pdf_rag` 는 예외. 앱 소스는 바꾸지 않았다(최소 변경·운영 동일성)
- 8GB GPU 에서 qwen3:14b 부분 offload → 응답 지연·호스트 메모리 압박. 측정값과 한계는 WINDOWS_GPU_COMPATIBILITY.md
- 이 PC 의 PCIe(GPU) 하드웨어 오류 이력(0x124 ×3, 0x116 ×3, 0x133 ×1, 2026-11-10~12-01): 무거운 단계마다 WHEA 이벤트 수를 기록한다
