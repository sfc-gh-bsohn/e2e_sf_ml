# Part 3: Agentic ML with Snowflake CoCo

> **한 줄 요약**: Part 1~2에서 손으로 다룬 Snowflake ML 기능을, 이제는 **자연어 프롬프트**로 CoCo에게 맡깁니다.
> 기능은 같고 인터페이스만 바뀝니다. 그리고 **앞에서 배운 사람이 CoCo를 더 잘 씁니다.**
>
> 이 가이드는 Snowflake 공식 가이드 [Agentic Machine Learning Best Practices with Snowflake CoCo](https://www.snowflake.com/en/developers/guides/agentic-machine-learning-best-practices-cortex-code/)의 베스트 프랙티스를 따릅니다.

---

## 0. 이 파트의 목표

| 구분 | 내용 |
|---|---|
| 대상 | Part 1(`01_E2E_ML_WORKFLOW.ipynb`), Part 2(`02_MLOPS_PIPELINE.ipynb`)를 마친 파트너 엔지니어 |
| 핵심 메시지 | ① CoCo가 쓰는 것도 결국 Feature Store, Registry, Task Graph, Model Monitor다 ② 사람은 **목표를 정하고, 결정을 승인하고, 결과를 검증**한다 ③ 고객 PoC 기간을 크게 줄일 수 있다 |
| 형식 | 실행 노트북이 아니라 **프롬프트 가이드 + 확인 체크리스트**. CoCo는 매번 조금씩 다른 코드를 만들기 때문에, "정답 코드"가 아니라 "확인할 결과"를 기준으로 진행합니다. |
| 소요 시간 | 60~90분 (AutoML 시간 예산 포함) |

### Agentic ML이란? (공식 정의 요약)
[Agentic ML with Snowflake CoCo](https://docs.snowflake.com/en/developer-guide/snowflake-ml/agentic-ml) 문서는 다음과 같이 설명합니다.

- CoCo는 ML 워크플로를 **스스로 계획하고, 코드를 쓰고, 실행하고, 결과를 평가하고, 오류를 고치며 반복**합니다.
- 사용자는 **목표를 정의하고, 핵심 결정을 승인하고, 원할 때 방향을 조정**합니다. 실행은 CoCo가 맡습니다.
- CoCo는 데이터, 모델, 노트북, 피처에 대한 **Snowflake 컨텍스트**를 알고 있으며, 모든 작업은 Snowflake의 거버넌스(롤/권한) 안에서 일어납니다.
- 내장된 **`$machine-learning` 스킬**이 하위 워크플로(Feature Store, Model Registry, Batch/Online Inference, Distributed Training, ML Jobs, Pipeline Orchestration, Experiment Tracking, Model Monitoring, ML Lineage, Debug Inference 등)를 안내합니다.
- CoCo가 작성한 코드는 노트북 셀(또는 로컬 파일)로 남으므로 **검토·재사용**할 수 있습니다.

### Part 1~2와의 관계

```
 Part 1  손으로 한 번          Part 2  자동으로 반복           Part 3  말로 시키기
 ─────────────────────        ─────────────────────         ─────────────────────
 피처 → 학습 → 등록 → 승격  →  Task Graph + ML Job +     →   "매주 재학습하고 더 좋으면
 → 모니터링 (노트북 셀)         Alert (파이프라인 코드)          승격하는 파이프라인 만들어줘"
                                                              (CoCo가 Part 1~2 수준의 코드를
          "어떻게 동작하는지 안다"                               작성·실행, 사람은 검토·승인)
```

---

## 1. 준비

### 1-1. 어디서 CoCo를 쓰나요?
| 환경 | 특징 | 랩 권장 |
|---|---|---|
| **Snowsight의 CoCo** (Workspaces 노트북과 통합) | 설치 없음. 노트북 셀을 CoCo가 직접 만들고 실행 | ✅ 파트너 계정 실습에 권장 |
| CoCo Desktop | 로컬 IDE. 파일·Git·브라우저 등 도구가 많음 | 데모/고급 사용자 |
| CoCo CLI | 터미널 기반. 자동화·CI 연동 | 고급 사용자 |

> **CLI를 쓴다면**: 시작 전에 `cortex --version`으로 버전을 확인하고, 필요하면 `cortex update`로 최신 버전으로 올리세요. (공식 가이드 권장)

### 1-2. 실습 공간 분리
CoCo가 Part 1~2 객체를 덮어쓰지 않도록 **별도 스키마**에서 진행합니다.

```sql
USE ROLE E2E_ML_ROLE;
CREATE SCHEMA IF NOT EXISTS E2E_ML_DB.COCO_LAB;
```

- 원천 데이터: `E2E_ML_DB.DEFAULT_SCHEMA.MORTGAGE_LENDING_DEMO_DATA` (Part 1 setup에서 적재)
- 작업 스키마: `E2E_ML_DB.COCO_LAB`
- 웨어하우스: `E2E_ML_WH` / 컴퓨트 풀: `E2E_ML_CPU_POOL`(Part 2 setup), 필요 시 `E2E_ML_GPU_POOL`

### 1-3. 공식 베스트 프랙티스와 이 랩에서의 적용
공식 가이드의 스킬 호출 권장(아래 0번)과 프롬프트 원칙 10가지(1~10번)입니다. CLI 버전 확인은 1-1에 있습니다.

| # | 공식 베스트 프랙티스 | 이 랩에서 하는 일 |
|---|---|---|
| 0 | **`$machine-learning` 스킬을 명시적으로 호출** (자동 호출은 비결정적) | Step 0에서 세션 시작 시 호출. 응답이 ML 워크플로를 따르지 않는 것 같으면 다시 호출 |
| 1 | **평이한 말로** 원하는 것을 설명 (방법이 아니라 의도) | 모든 프롬프트가 자연어. 코드/SQL을 미리 쓰지 않음 |
| 2 | **맥락은 처음에 충분히, 한 턴에는 목표 하나** | Step 0에서 배경·라벨·지표·제약을 한 번에 전달. 이후 각 프롬프트는 목표 1개 |
| 3 | **구체적이고 처방적으로** (요구사항·방법·제약 명시) | DB.스키마, 테이블, 컴퓨트, 지표(F1), 시간 예산을 명시 |
| 4 | **작게 시작해 반복** (한 단계씩 만들고 검증 후 후속 프롬프트로 개선) | 각 Step = 기본 프롬프트 1개 + **후속 프롬프트** 1~2개 |
| 5 | **복잡한 작업은 `/plan`부터** | Step 6(파이프라인)은 계획을 먼저 받고 검토한 뒤 실행 |
| 6 | **핵심 정보를 다시 말해주기** (긴 대화에서 지시·발견·정정 재확인) | 후속 프롬프트에 "F1 기준 유지", "앞에서 찾은 중요 피처" 등을 다시 언급. §3 예시 참고 |
| 7 | **모르면 무엇이 가능한지 묻기** | "What skills are available?", "다음에 할 수 있는 단계가 뭐야?" |
| 8 | **수락 전에 검토** (DDL/DML, 컴퓨트 풀 생성) | 각 Step의 "검토 포인트". 모르면 "왜 이렇게 해?", "이걸 실행하면 뭐가 바뀌어?" |
| 9 | **권한·RBAC 변경은 하나씩 확인** | GRANT, 컴퓨트 풀, 스테이지 생성 제안이 나오면 멈추고 대상 롤·권한을 확인 |
| 10 | **작은 샘플로 먼저 검증** (`TABLESAMPLE` / `LIMIT 100`) | Step 3(학습), Step 6(파이프라인) 전에 소량 데이터로 끝까지 한 번 실행 |

이에 더해 이 랩의 운영 규칙:
- **비용이 드는 결정은 사람이 한다.** GPU 풀, 상시 SPCS 서비스(`min_instances`), 스케줄 주기, 모니터 갱신 주기
- **결과는 Snowsight에서 직접 확인한다.** CoCo의 요약만 믿지 말고 Registry, Experiments, Task Graph 화면을 엽니다.

---

## 2. 실습 시나리오

각 단계는 **기본 프롬프트(목표 1개) → 후속 프롬프트(개선 1개씩) → 확인 위치 → 검토 포인트**로 구성됩니다.
프롬프트는 예시입니다. 그대로 써도 되고, 자기 말로 바꿔도 됩니다.

### Step 0. 세션 시작: 스킬 호출과 맥락 전달 (BP 0, 2, 7)
**프롬프트 1: 스킬 호출과 가능한 작업 확인**
```text
$machine-learning
이 스킬로 할 수 있는 ML 워크플로 단계를 알려줘.
```

**프롬프트 2: 맥락을 한 번에 전달** (이후 모든 단계의 기준이 됩니다)
```text
배경: 미국 주택담보대출 신청 데이터로, 신청이 승인될지(MORTGAGERESPONSE, 0/1)를 예측하는 이진 분류 모델을 만들려고 해.
데이터: E2E_ML_DB.DEFAULT_SCHEMA.MORTGAGE_LENDING_DEMO_DATA (키 LOAN_ID, 타임스탬프 TS)
작업 공간: 모든 객체는 E2E_ML_DB.COCO_LAB에 만들어. DEFAULT_SCHEMA의 기존 객체는 수정하지 마.
컴퓨트: 웨어하우스 E2E_ML_WH, 학습은 컴퓨트 풀 E2E_ML_CPU_POOL. GPU 풀은 내가 허락할 때만 써.
평가: 라벨이 불균형할 수 있으니 주 지표는 F1로 해.
제약: 객체 생성, GRANT, 컴퓨트 풀 사용 전에는 항상 나에게 확인받아.
지금은 아무것도 실행하지 말고, 이해한 내용을 요약만 해줘.
```
**검토 포인트**: CoCo의 요약이 DB/스키마, 라벨, 지표, 제약을 정확히 반영하는가? 틀린 곳은 지금 바로잡습니다.

---

### Step 1. 데이터 탐색 (Part 1 Scene: 데이터 읽기)
**기본 프롬프트**
```text
MORTGAGE_LENDING_DEMO_DATA를 탐색해줘. 컬럼별 타입, 결측치, 라벨 분포를 요약해줘.
```
**후속 프롬프트**
```text
예측 시점에 쓰면 안 되는(누수 위험) 컬럼이나 식별자 컬럼이 있는지 알려줘.
```
**기대 결과**: 행 수(약 37만), 라벨 양성 비율(약 78%), 컬럼 요약, 누수 위험 컬럼 의견
**확인 위치**: CoCo가 만든 노트북 셀 / 실행된 SQL
**검토 포인트**
- 라벨 불균형(약 78:22)을 언급했는가? → Step 0에서 정한 F1 지표가 타당한지 확인
- `LOAN_ID`처럼 식별자를 피처에서 빼라고 했는가?

---

### Step 2. 피처 엔지니어링 + Feature Store (Part 1 Scene: 피처, Feature View, Dataset)
**기본 프롬프트: 피처 정의와 등록**
```text
LOAN_ID 엔티티 기준으로 피처를 만들어 Feature View로 등록해줘.
피처: 소득/대출금 비율, 카운티 평균 소득, 카운티 평균보다 소득이 높은지 여부, 카운티별 최근 30일 평균 대출금.
```
**후속 프롬프트 1: 피처 개선** (한 번에 한 가지)
```text
이 피처들 중 MORTGAGERESPONSE와 상관이 가장 높은 것은? 중복되거나 분산이 거의 0인 피처가 있으면 빼고 Feature View 새 버전으로 등록해줘.
```
**후속 프롬프트 2: 학습용 Dataset**
```text
최신 Feature View 버전으로 point-in-time 정확성을 보장하는 학습용 Dataset을 만들어줘.
```
**기대 결과**: Entity, Feature View(Managed, Dynamic Table 기반, 버전 2개), 버전이 있는 Dataset
**확인 위치**: Snowsight **AI & ML » Features** » `COCO_LAB` / Feature View의 **Lineage** 탭
**검토 포인트**
- Part 1에서 직접 만든 Feature View와 **같은 개념**(엔티티, 타임스탬프, refresh)이 쓰였는가?
- 30일 이동 평균이 **현재 신청 이전 데이터만** 쓰도록 정의되었는가? (누수 방지)
- Feature View 생성 시 제안된 refresh 주기와 웨어하우스는 적절한가? (비용)

---

### Step 3. 학습과 평가: AutoML (Part 1 Scene: 학습, HPO, Experiments)
**기본 프롬프트 1: 작은 샘플로 먼저 검증** (BP 10)
```text
본 학습 전에 Dataset을 TABLESAMPLE로 약 1%만 뽑아서, 학습 → 평가 → 결과 저장까지 끝까지 한 번 실행해줘.
패키지 누락이나 타입 불일치 같은 문제가 있는지만 확인하고 싶어.
```
**기본 프롬프트 2: 본 학습**
```text
샘플 실행이 문제없으면, 전체 Dataset으로 여러 모델 아키텍처를 시도해서 가장 좋은 모델을 찾아줘.
학습 데이터의 20%를 검증용으로 쓰고, 주 지표는 F1, 시간 예산은 20분, 각 실행은 Experiment에 기록해줘.
```
**기대 결과** (AutoML 스킬의 흐름)
1. 설정 제안(작업 유형, 지표, 시간 예산, 시도 계획) → **사용자 승인**
2. 품질 게이트: 누수 탐지, 베이스라인 점수, EDA
3. 피처 엔지니어링·여러 프레임워크 학습·튜닝 (시도마다 지표/리더보드/과적합 점검 보고)
4. 결과 정리와 다음 단계 제안 (등록, 배치 추론, 모니터링 등)

**후속 프롬프트 1: 해석과 누수 점검** (핵심 정보 재언급, BP 6)
```text
가장 좋은 모델의 F1을 끌어올린 피처가 무엇인지 SHAP로 설명해줘. 데이터 누수를 일으킬 수 있는 피처가 있으면 표시해줘.
```
**후속 프롬프트 2: 튜닝** (지표 재확인)
```text
1등 모델에 대해 grid search가 아닌 방식으로 하이퍼파라미터 튜닝을 해줘. 라벨 불균형을 고려하고, 평가는 계속 F1로 해줘.
```
**확인 위치**: Snowsight **AI & ML » Experiments** (시도별 지표·파라미터 비교), 노트북의 의사결정 기록 셀
**검토 포인트**
- 샘플 실행에서 발견된 문제를 본 학습 전에 고쳤는가?
- Part 1의 베이스라인(과적합) → HPO 모델 흐름과 비교해 **train/test 차이**를 점검했는가?
- 시간 예산을 지켰는가? 컴퓨트를 무엇을 썼는가? (GPU를 쓰려 하면 승인 전에 이유를 묻기)

---

### Step 4. Registry 등록과 승격 판단 (Part 1 Scene: Model Registry, 메타데이터, default 버전)
**기본 프롬프트: 등록**
```text
가장 좋은 모델을 E2E_ML_DB.COCO_LAB의 Model Registry에 MORTGAGE_COCO_MODEL로 등록하고, 평가 단계의 지표를 메트릭으로 기록해줘.
```
**후속 프롬프트 1: 메타데이터 보강**
```text
학습 Dataset 버전, Feature View 버전, 하이퍼파라미터 설정을 이 모델 버전의 메타데이터로 추가해줘.
```
**후속 프롬프트 2: 버전 비교와 승격 추천**
```text
MORTGAGE_COCO_MODEL의 모든 버전을 F1 순으로 보여주고, 어떤 버전을 production(default)으로 올릴지 추천해줘.
E2E_ML_DB.DEFAULT_SCHEMA.MORTGAGE_LENDING_MLOPS_V0의 default 버전과도 같은 테스트 데이터로 F1을 비교해줘.
```
**기대 결과**: 새 모델/버전, 지표·메타데이터, 버전 비교표와 승격 추천
**확인 위치**: Snowsight **AI & ML » Models** » `MORTGAGE_COCO_MODEL`
**검토 포인트**
- `sample_input_data`로 Snowpark DataFrame을 써서 **리니지**가 이어지는가?
- 비교가 **같은 테스트 데이터**로 이루어졌는가? (다르면 비교 무의미)
- 승격(default 변경)은 **사람이 결정**합니다. 추천 근거를 읽고 승인하세요.

---

### Step 5. 추론 (Part 1 Scene: 세 가지 추론 방식)
**기본 프롬프트**
```text
MORTGAGE_COCO_MODEL로 E2E_ML_DB.DEFAULT_SCHEMA.DEMO_MORTGAGE_LENDING_TEST_V0를 배치 추론해서 E2E_ML_DB.COCO_LAB.COCO_PREDICTIONS 테이블에 저장해줘.
```
**후속 프롬프트**
```text
같은 추론을 SQL로 하는 예시를 보여줘.
```
**기대 결과**: 웨어하우스 배치 추론(`mv.run()`) 결과 테이블, `MODEL(...)!PREDICT(...)` SQL 예시
**검토 포인트**
- CoCo가 **실시간(SPCS) 대신 웨어하우스 배치**를 고른 이유를 설명하는가?
- 실시간 서비스가 필요하다고 하면 어떤 비용(상시 컴퓨트 풀)이 드는지 언급하는가?

> **선택**: "이 모델을 실시간 REST 엔드포인트로 배포해줘"라고 요청해 보고, CoCo가 컴퓨트 풀·인스턴스 수와 **권한(BIND SERVICE ENDPOINT 등)**을 어떻게 제안하는지 확인합니다. 실습 후 **반드시 서비스를 삭제**하세요.

---

### Step 6. 파이프라인 자동화 (Part 2 전체) — `/plan` 사용 (BP 5)
**프롬프트 1: 계획만 받기**
```text
/plan
E2E_ML_DB.COCO_LAB에 매주 월요일 09:00(Asia/Seoul)에 실행되는 재학습 파이프라인을 만들고 싶어.
Feature View에서 새 Dataset을 만들고, 학습은 E2E_ML_CPU_POOL에서 ML Job으로 실행하고,
테스트 F1이 현재 default 버전보다 좋을 때만 승격하는 구조야. 실행하지 말고 계획만 보여줘.
```
**검토**: 계획의 태스크 구성, 분기 조건, 필요한 권한(EXECUTE TASK 등)과 컴퓨트를 읽고, 바꿀 점을 말한 뒤 승인합니다.

**프롬프트 2: 소량 데이터로 시험 배포**
```text
계획대로 구현해줘. 단, 먼저 Dataset을 LIMIT 100으로 만드는 테스트 모드로 배포하고, 스케줄은 끈 상태에서 한 번 수동 실행해서 결과를 보여줘.
```
**프롬프트 3: 본 설정 전환**
```text
테스트 실행이 성공했으니 테스트 모드를 끄고 전체 데이터로 바꿔줘. 스케줄은 아직 켜지 마.
```
**기대 결과**: Task Graph(DAG) 정의 코드와 배포, 수동 실행 결과
**확인 위치**: Snowsight **Transformation » Tasks** » DAG **Graph** 탭 / **AI & ML » Jobs**
**검토 포인트** (Part 2를 해본 사람만 할 수 있는 검토)
- 학습 태스크가 `@remote`(ML Job)로, 오케스트레이션은 웨어하우스 태스크로 나뉘었는가?
- 분기(`DAGTaskBranch`)의 반환값이 태스크 이름과 정확히 일치하는가?
- 분기 뒤 공통 단계를 일반 태스크로 연결해 **항상 skip되는 구조**가 되지 않았는가?
- 새로 제안된 **GRANT**가 있다면 대상 롤과 권한 범위를 하나씩 확인했는가? (BP 9)
- 스케줄을 켰다면 실습 후 **suspend** 했는가?

---

### Step 7. 모니터링, 알림, 리니지 (Part 1~2 Scene: Model Monitor, Alert, Lineage)
**기본 프롬프트: 모니터**
```text
MORTGAGE_COCO_MODEL의 Model Monitor를 설정해줘. 예측 결과 테이블은 COCO_PREDICTIONS이고 기준(baseline)은 학습 데이터야. 드리프트와 성능(F1)을 모두 추적해줘.
```
**후속 프롬프트 1: 알림 임계값**
```text
INCOME 피처의 PSI가 0.2를 넘거나 F1이 기준 대비 5% 이상 떨어지면 알림 로그를 남기는 Alert를 만들어줘.
```
**후속 프롬프트 2: 현재 상태 요약**
```text
지금 모니터의 드리프트와 성능 지표를 보여주고, 임계값을 넘은 것이 있는지 요약해줘.
```
**후속 프롬프트 3: 리니지**
```text
MORTGAGE_COCO_MODEL은 어떤 데이터로 학습됐어? 원천 테이블부터 전체 리니지를 보여줘.
```
**기대 결과**: Model Monitor, Alert, 지표 요약, 리니지 경로 (원천 테이블 → Feature View → Dataset → Model)
**검토 포인트**
- 성능 지표를 추적하려면 실제 라벨 컬럼이 필요합니다. CoCo가 이 조건을 확인했는가?
- 모니터 `REFRESH_INTERVAL`이 실습 후에도 짧게(분 단위) 남아 있지 않은가? (비용)
- Alert가 생성 후 **suspended 상태**라는 점, 그리고 Alert 소유 롤(E2E_ML_ROLE)과 필요한 권한(EXECUTE ALERT)을 안내했는가?

---

### Step 8. 디버깅 (CoCo가 특히 강한 영역)
일부러 문제를 만들고 CoCo에게 고치게 합니다. 예:

| 상황 | 프롬프트 |
|---|---|
| 입력 컬럼이 빠진 추론 | `"이 셀에서 mv.run() 오류가 나. 원인 찾고 고쳐줘"` |
| 권한 오류 | `"Insufficient privileges 오류가 나. 어떤 권한이 필요한지 알려줘"` |
| 서비스 실패 | `"모델 서비스가 RUNNING이 안 돼. 로그 보고 원인 찾아줘"` |

**검토 포인트**
- CoCo가 **로그·시그니처·권한을 직접 조회**해서 원인을 근거와 함께 설명하는가?
- 권한 오류의 해결책으로 ACCOUNTADMIN 사용이나 넓은 GRANT를 제안하면, **최소 권한**으로 바꿔 달라고 요청합니다. (BP 9)

---

## 3. 긴 대화에서 방향 유지하기 (BP 6)

대화가 길어지면 CoCo는 **처음 요청과 가장 최근 턴**에 집중합니다. 아래처럼 핵심을 다시 말해 주세요.

| 상황 | 프롬프트 예시 |
|---|---|
| 지시 재확인 | `"이번엔 LightGBM으로 해보자. 평가는 계속 F1로, 객체는 계속 COCO_LAB에 만들어."` |
| 발견 상기 | `"앞에서 INCOME/LOAN_AMOUNT 비율이 가장 중요한 피처였지. 그걸 바탕으로 새 피처 두 개를 만들어줘."` |
| 정정 | `"그건 잘못된 테이블이야. 다음 단계는 E2E_ML_DB.COCO_LAB.COCO_PREDICTIONS로 해줘."` |
| 길을 잃었을 때 | `"지금까지 만든 객체와 남은 단계를 정리해줘."` / `"What skills are available?"` |

> ❌ 피해야 할 프롬프트: `"다른 알고리즘도 해보고, 피처도 추가하고, 데이터 품질도 고치고, 더 빠르게 해줘."`
> 서로 관련 없는 변경을 한 번에 요청하면 품질이 떨어집니다. 하나씩 나눠서 요청하세요.

---

## 4. 손코딩 vs CoCo 비교 (발표용)

| 작업 | Part 1~2 (직접 작성) | Part 3 (CoCo) | 공통 기반 |
|---|---|---|---|
| 피처 + Feature View + Dataset | 셀 약 20개 | 프롬프트 3개 + 승인 | Feature Store |
| 학습 + HPO + 실험 비교 | 셀 약 15개 | 샘플 검증 + AutoML + 후속 2개 | Container Runtime, Tuner, Experiments |
| 등록 + 비교 + 승격 | 셀 약 15개 | 프롬프트 3개 + 승격 결정 | Model Registry |
| 재학습 파이프라인 | 노트북 전체 (Part 2) | `/plan` + 시험 배포 + 전환 | Task Graph, ML Jobs |
| 드리프트 감시 + 알림 | SQL 셀 여러 개 | 프롬프트 3개 | Model Monitor, Alert |

> **메시지**: 줄어드는 것은 "타이핑과 문서 찾기"이고, 남는 것은 "**판단**"입니다. 어떤 지표로 평가할지, 언제 승격할지, 얼마의 비용과 권한을 쓸지는 사람이 정합니다. Part 1~2는 그 판단을 할 수 있게 해 주는 기초입니다.

---

## 5. 파트너를 위한 다음 단계

1. **고객 PoC 가속**: 고객 데이터로 Step 0~4를 하루 안에 시연 → 결과 노트북을 고객에게 그대로 전달
2. **커스텀 스킬 만들기**: 반복되는 고객 패턴(예: 업종별 이탈 예측 템플릿, 회사 표준 명명 규칙, 승인 절차)을 CoCo 스킬로 만들어 팀 전체가 재사용. Step 0의 "맥락 전달 프롬프트"는 스킬로 만들기 좋은 첫 후보입니다.
3. **프로그래밍 방식 활용**: CoCo Agent SDK(Python/TypeScript)로 반복 작업을 자동화 (Preview)
4. **참고 자료**
   - [Agentic ML with Snowflake CoCo (문서)](https://docs.snowflake.com/en/developer-guide/snowflake-ml/agentic-ml)
   - [Quickstart: Agentic Machine Learning Best Practices with Snowflake CoCo](https://www.snowflake.com/en/developers/guides/agentic-machine-learning-best-practices-cortex-code/)
   - [Quickstart: Build Your First ML Model in Snowflake with Agentic ML](https://www.snowflake.com/en/developers/guides/build-your-first-ml-model-in-snowflake-with-agentic-ml/)
   - [Best Practices for Snowflake CoCo CLI](https://www.snowflake.com/en/developers/guides/best-practices-cortex-code-cli/)

---

## 6. 정리 체크리스트

- [ ] SPCS 서비스를 만들었다면 삭제 (`DROP SERVICE ...`)
- [ ] Task Graph 스케줄 suspend 또는 삭제
- [ ] Alert 삭제, Model Monitor 삭제 또는 갱신 주기 늘리기
- [ ] CoCo가 실습 중 추가한 **GRANT**가 있다면 검토 후 회수
- [ ] Workspaces 노트북 서비스 Suspend (Connected ▾ » 서비스 » Suspend)
- [ ] (선택) 실습 스키마 삭제: `DROP SCHEMA E2E_ML_DB.COCO_LAB;`

> 팁: 마지막에 CoCo에게 `"이번 세션에서 만든 Snowflake 객체와 권한 변경 목록을 보여주고, 비용이 계속 나가는 것만 정리해줘"`라고 요청해 보세요. 정리도 프롬프트로 할 수 있습니다. 실행 전에는 삭제 대상 목록을 꼭 확인하세요.
