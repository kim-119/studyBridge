# Architecture Decision Records — StudyBridge 통합 배포

| ADR | Title | Status | Date |
|-----|-------|--------|------|
| [0001](0001-portable-docker-baseline.md) | 이식형 Docker 기준선: 버전 고정과 운영 대비 의도적 차이 | accepted (#9 는 ADR-0002 D1 로 대체) | 2026-12-01 |
| [0002](0002-windows-validation-official-models.md) | Windows 실검증 — 모델 공식 다운로드 우선, 스크립트 이식성, 테스트 DB AI 스키마, FastAPI 이미지 | 결정별(accepted/proposed) | 2026-12-01 |
| [0003](0003-minio-tls-android-offline.md) | AWS S3 → MinIO, 단일 HTTPS 진입점(사설 CA), Android Portable 빌드, 오프라인 이미지 패키지 | accepted(D7 proposed) | 2026-12-01 |
| [0004](0004-unified-studybridge-compose.md) | 단일 Compose 프로젝트 `studybridge` 통합 배포 패키지(DB 초기화 SQL·APK 배포 서버·외부 AI 연결) | 결정별(accepted/proposed) | 2026-12-01 |

0001~0003 은 ops/portable(원본 저장소)에서 복사한 이력이다. 그 안의 경로(ops/portable/…)는 원본 저장소 기준이다.
