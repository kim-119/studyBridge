# 제3자 구성요소 라이선스 안내 (오프라인 이미지 패키지 재배포용)

`images/*.tar` 는 아래 이미지를 **수정 없이** `docker save` 한 것이다. 패키지를 다른 사람에게 넘길 때 이 문서를 함께 둔다.
각 이미지 안의 SBOM(Chainguard: `/var/lib/db/sbom/*.spdx.json`)·패키지 메타데이터가 구성요소별 라이선스의 1차 근거다.

| 이미지(오프라인 태그) | 구성요소 | 라이선스 | 소스 |
|---|---|---|---|
| studybridge-offline/minio | MinIO RELEASE.2026-11-23T00-10-37Z (Chainguard/Wolfi 빌드) | **AGPL-3.0-or-later** | https://github.com/minio/minio , 빌드 정의 https://github.com/chainguard-images/images/tree/main/images/minio |
| studybridge-offline/minio-client | mc RELEASE.2025-08-13T08-35-41Z | **AGPL-3.0-or-later** | https://github.com/minio/mc |
| studybridge-offline/ollama:* | Ollama 0.24.0 / 0.40.11 (+ CUDA 런타임 라이브러리) | MIT(Ollama), NVIDIA CUDA EULA(런타임 라이브러리) | https://github.com/ollama/ollama |
| studybridge-offline/pgvector | PostgreSQL 16 + pgvector 0.8.2 | PostgreSQL License | https://github.com/pgvector/pgvector |
| studybridge-offline/redis | Redis 7.4.9 | RSALv2 / SSPLv1 (Redis 7.4 부터) — 내부 사용 가능, 관리형 서비스로 재판매 금지 | https://github.com/redis/redis |
| studybridge-offline/nginx | nginx 1.27 (Alpine) | BSD-2-Clause | https://nginx.org |
| studybridge-offline/python | Python 3.12.3 slim | PSF License | https://www.python.org |
| studybridge-offline/backend·frontend·fastapi | StudyBridge (kim-119/studyBridge) + 의존 라이브러리 | 저장소 라이선스 + 각 의존성(SBOM: FastAPI 는 `state/windows-validation-20261201/sbom-*.spdx.json`) | https://github.com/kim-119/studyBridge |
| 모델 가중치(이미지에 없음) | qwen3:14b, qwen3-vl:4b-instruct, multilingual-e5-base | Apache-2.0(Qwen3), MIT(e5) — 모델 카드 확인 | Ollama 레지스트리 / Hugging Face |

MinIO·mc(AGPL): 이 프로젝트는 수정 없이 컨테이너로 내부 사용한다. 수정본을 네트워크 서비스로 제공하면 수정 소스 공개 의무가 생긴다.
위 라이선스 표기는 2026-12-01 기준 조사 결과이며 법률 자문이 아니다. 배포 전 각 저장소의 LICENSE 를 확인할 것.
