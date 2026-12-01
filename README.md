# Snowflake ML End-to-End 워크숍 (파트너 랩)

Snowflake Container Runtime과 Snowflake ML을 활용해 **주택담보대출 응답 예측(`MORTGAGERESPONSE`)** 모델을 처음부터 끝까지 구축하고, MLOps 자동화·Agentic ML·SQL ML Functions까지 단계적으로 실습하는 워크숍 저장소입니다.

---

## 전체 구성

```text
Part 1 (손으로 한 번)         Part 2 (자동으로 반복)          Part 3 (자연어로 시키기)        Part 4 (SQL만으로 ML)
──────────────────────       ──────────────────────         ──────────────────────         ──────────────────────
Feature Store → 학습/HPO      Stream → Task Graph(DAG)       Snowflake CoCo 프롬프트로       CLASSIFICATION
→ Model Registry → 추론       → ML Job(@remote) → 분기 승격   탐색·피처·AutoML·배포·모니터    FORECAST
→ SHAP → Model Monitor        → Finalizer 배치 → Alert 루프   워크플로 자동 수행              ANOMALY_DETECTION
→ 분산 학습 · SPCS 서빙                                                                     TOP_INSIGHTS
```

| 파트 | 파일 | 사전 설정 | 핵심 주제 |
|---|---|---|---|
| **Part 1** | `01_E2E_ML_WORKFLOW.ipynb` | `01_SETUP.sql` | Feature Store, Dataset(Point-in-time), 전처리, XGBoost/HPO, Experiments, Model Registry, 추론 3종(WH/SQL/SPCS), SHAP, Model Monitor, Ray 분산 학습 |
| **Part 2** | `02_MLOPS_PIPELINE.ipynb` | `02_SETUP.sql` | Append-Only Stream, Task Graph(DAG), `@remote` ML Job, 챔피언/챌린저 분기 승격, Finalizer 배치 추론, 운영 Model Monitor + Alert 자동 재학습 루프 |
| **Part 3** | `03_AGENTIC_ML_WITH_COCO.md` | Part 1~2 완료 | Snowflake CoCo(`$machine-learning`)를 활용한 Agentic ML 프롬프트 가이드 및 검증 체크리스트 |
| **Part 4** | `04_ML_FUNCTIONS_SQL.ipynb` | `01_SETUP.sql` | Python 없이 SQL만으로 수행하는 Snowflake ML Functions (`CLASSIFICATION`, `FORECAST`, `ANOMALY_DETECTION`, `TOP_INSIGHTS`) |

---

## 저장소 구조

```text
.
├── 01_SETUP.sql                         # Part 1 사전 설정 (Role, WH, DB/Schema, EAI, GPU Pool, Image Repo, 데모 데이터 적재)
├── 01_E2E_ML_WORKFLOW.ipynb             # Part 1: End-to-End ML 워크플로 실습 노트북
├── 02_SETUP.sql                         # Part 2 사전 설정 (EXECUTE TASK/ALERT 권한, ML Job용 CPU Pool)
├── 02_MLOPS_PIPELINE.ipynb              # Part 2: MLOps 지속적 학습 파이프라인 노트북
├── 03_AGENTIC_ML_WITH_COCO.md           # Part 3: CoCo 기반 Agentic ML 프롬프트 가이드
├── 04_ML_FUNCTIONS_SQL.ipynb            # Part 4: SQL ML Functions 실습 노트북
├── session/                             # 발표·사전 학습용 인터랙티브 HTML 가이드
│   ├── 00_ML_CONCEPTS_GUIDE.html        # ML 기본 개념 가이드 (비전공·입문 엔지니어용, 인터랙티브 위젯 포함)
│   ├── 01_LAB_OVERVIEW.html             # Part 1 흐름 · 실행 환경 요약 모션 슬라이드
│   ├── 02_LAB_OVERVIEW.html             # Part 2 DAG · Alert 루프 요약 모션 슬라이드
│   └── 02_MLOPS_LINEAGE_GUIDE.html      # Part 2 객체 · 리니지 상세 가이드 (인터랙티브 리니지 맵 & 시뮬레이터)
└── images/                              # 노트북 내 Snowsight 콘솔 캡처 이미지
```

---

## 사전 요구사항

- **Snowflake 계정**: GPU 컴퓨트 풀을 지원하는 리전의 Non-trial 계정
- **권한**: 초기 셋업(`01_SETUP.sql`, `02_SETUP.sql`) 실행을 위한 `ACCOUNTADMIN` 롤
- **실행 환경**: Snowsight **Notebooks in Workspaces** (Container Runtime)
  - 노트북 설정에서 `SYSTEM_COMPUTE_POOL_CPU`(`CPU_X64_S`)와 `01_SETUP.sql`이 생성한 External Access Integration(`E2E_ML_EXTERNAL_ACCESS`)을 연결해 실행합니다. (`E2E_ML_GPU_POOL`은 SPCS 모델 서빙에 사용)
- **소유권 통일**: Part 1과 Part 2 노트북 모두 상단에서 `LAB_ROLE = "E2E_ML_ROLE"`로 전환해 실행합니다. 같은 롤이 모델·Feature View·DAG·Monitor·Alert를 소유해야 Alert의 `EXECUTE TASK`가 권한 오류 없이 동작합니다.

---

## 시작하기

### 1. Part 1 실행
1. Snowsight SQL 워크시트에서 **`01_SETUP.sql`**을 `ACCOUNTADMIN`으로 전체 실행합니다.
   - 생성 객체: `E2E_ML_ROLE`, `E2E_ML_WH`, `E2E_ML_DB.DEFAULT_SCHEMA`, `E2E_ML_GPU_POOL`, `E2E_ML_EXTERNAL_ACCESS`, `E2E_ML_IMAGE_REPO`, `MORTGAGE_LENDING_DEMO_DATA`
2. **`01_E2E_ML_WORKFLOW.ipynb`**을 Snowsight Workspace에 가져와 Container Runtime으로 순서대로 실행합니다.

### 2. Part 2 실행
1. Part 1 완료 후, Snowsight SQL 워크시트에서 **`02_SETUP.sql`**을 `ACCOUNTADMIN`으로 전체 실행합니다.
   - 추가 설정: `E2E_ML_ROLE`에 `EXECUTE TASK`, `EXECUTE ALERT`, `SNOWFLAKE.ALERT_VIEWER` 부여 및 ML Job 전용 `E2E_ML_CPU_POOL`(`CPU_X64_S`) 생성
2. **`02_MLOPS_PIPELINE.ipynb`**을 실행해 스트림 기반 재학습 DAG, 운영 Model Monitor, 드리프트 Alert 자동 재학습 루프를 확인합니다.
3. 코드 내 객체 관계가 헷갈릴 때는 `session/02_MLOPS_LINEAGE_GUIDE.html`을 브라우저로 열어 함께 참고하세요.

### 3. Part 3 & Part 4 실행
- **Part 3**: `03_AGENTIC_ML_WITH_COCO.md`의 단계별 프롬프트를 Snowflake CoCo에 입력하며 `E2E_ML_DB.COCO_LAB` 스키마에서 Agentic ML을 실습합니다.
- **Part 4**: `04_ML_FUNCTIONS_SQL.ipynb`을 실행해 `E2E_ML_DB.ML_FUNCTIONS` 스키마에서 SQL 기반 ML Functions 4종을 실습합니다(`01_SETUP.sql`의 `MORTGAGE_LENDING_DEMO_DATA` 사용).

---

## 세션 보조 자료 (`session/`)

로컬 브라우저에서 HTML 파일을 바로 열어 사용할 수 있습니다(외부 네트워크 의존성 없음).

- **`00_ML_CONCEPTS_GUIDE.html`**: 피처·라벨, Point-in-time 조인, 전처리, 혼동 행렬·F1, 과적합, HPO, SHAP, PSI 드리프트/Skew 등 ML 기본 개념을 인터랙티브 위젯으로 설명합니다. (`←`/`→` 섹션 이동, `T` 목차 토글)
- **`01_LAB_OVERVIEW.html` / `02_LAB_OVERVIEW.html`**: Part 1·Part 2 전체 흐름과 실행 환경을 단계별 모션 슬라이드로 요약합니다. (`F` 전체화면, `H` 컨트롤 숨김)
- **`02_MLOPS_LINEAGE_GUIDE.html`**: Part 2에서 생성되는 25개 객체(테이블·뷰·스트림·스테이지·DAG·모델 버전·모니터·Alert)의 리니지와 Stream 오프셋·분기 승격·드리프트 루프를 시각화합니다.

---

## 실습 종료 후 정리 (비용 관리)

실습이 끝나면 계속 과금될 수 있는 리소스를 반드시 정리하세요.

- **Part 1**: 노트북 마지막 정리 셀에서 SPCS 추론 서비스 삭제 (`DELETE SERVICE`) 및 필요 시 Model Monitor 중지
- **Part 2**: 노트북 마지막 정리 셀에서 `MORTGAGE_RETRAIN_DAG` 일시 중지/삭제, `MORTGAGE_DRIFT_ALERT`·`MORTGAGE_LENDING_PROD_MONITOR` 삭제, `02_SETUP.sql` 하단 SQL로 `E2E_ML_CPU_POOL` 정리
- **Part 4**: 노트북 마지막 셀에서 `E2E_ML_DB.ML_FUNCTIONS` 스키마 삭제
