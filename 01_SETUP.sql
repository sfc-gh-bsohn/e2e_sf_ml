/*******************************************************************************
 * End-to-End ML on Container Runtime - Partner Lab Setup
 *
 * Run this whole script ONCE as ACCOUNTADMIN in a Snowsight SQL worksheet
 * ("Run All"). It creates every object the lab notebook expects:
 *
 *   Role                 E2E_ML_ROLE              (granted to the current user)
 *   Warehouse            E2E_ML_WH
 *   Database / Schema    E2E_ML_DB.DEFAULT_SCHEMA
 *   GPU compute pool     E2E_ML_GPU_POOL          (1-4 nodes, auto-suspend)
 *   Network rule + EAI   E2E_ML_EXTERNAL_ACCESS   (PyPI, Anaconda, GitHub raw)
 *   Image repository     E2E_ML_DB.DEFAULT_SCHEMA.E2E_ML_IMAGE_REPO
 *   Demo data table      E2E_ML_DB.DEFAULT_SCHEMA.MORTGAGE_LENDING_DEMO_DATA
 *
 * If you rename anything here, update the configuration cell at the top of
 * 01_E2E_ML_WORKFLOW.ipynb accordingly.
 *
 * Requirements: a non-trial account in a region that supports GPU compute
 * pools, and the ACCOUNTADMIN role.
 ******************************************************************************/

USE ROLE ACCOUNTADMIN;

-- -----------------------------------------------------------------------------
-- 1. Role
-- -----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS E2E_ML_ROLE;
GRANT ROLE E2E_ML_ROLE TO ROLE SYSADMIN;

SET MY_USER = CURRENT_USER();
GRANT ROLE E2E_ML_ROLE TO USER IDENTIFIER($MY_USER);

-- 모델 서빙 엔드포인트를 외부에 노출하기 위한 권한 (SPCS ingress)
--  - 모델 레지스트리의 모델을 SPCS(Snowpark Container Services) 서비스로 배포할 때
--    (예: model.create_service(..., ingress_enabled=True)) 서비스 엔드포인트를
--    public(ingress)으로 열려면 BIND SERVICE ENDPOINT 권한이 필요합니다.
--  - 이 권한이 없으면 서비스 안에서 SQL 함수로 추론하는 것은 가능하지만,
--    HTTPS URL(REST API)로 Snowflake 바깥에서 모델을 호출할 수는 없습니다.
--  - 계정(ACCOUNT) 수준 권한이라 보통 ACCOUNTADMIN(또는 MANAGE GRANTS 권한이 있는 롤)이
--    부여해야 하므로, ACCOUNTADMIN으로 실행하는 이 셋업 단계에서 미리 부여합니다.
GRANT BIND SERVICE ENDPOINT ON ACCOUNT TO ROLE E2E_ML_ROLE;

-- -----------------------------------------------------------------------------
-- 2. Warehouse, database, schema
-- -----------------------------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS E2E_ML_WH
    WAREHOUSE_SIZE = 'SMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE;
GRANT USAGE, OPERATE ON WAREHOUSE E2E_ML_WH TO ROLE E2E_ML_ROLE;

CREATE DATABASE IF NOT EXISTS E2E_ML_DB;
CREATE SCHEMA IF NOT EXISTS E2E_ML_DB.DEFAULT_SCHEMA;

-- -----------------------------------------------------------------------------
-- 3. External access (pip install in the notebook, data download,
--    and image build for model serving)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE NETWORK RULE E2E_ML_DB.DEFAULT_SCHEMA.E2E_ML_EGRESS_RULE
    MODE = EGRESS
    TYPE = HOST_PORT
    VALUE_LIST = (
        'pypi.org',
        'pypi.python.org',
        'pythonhosted.org',
        'files.pythonhosted.org',
        'conda.anaconda.org',
        'repo.anaconda.com',
        'raw.githubusercontent.com'
    );

CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION E2E_ML_EXTERNAL_ACCESS
    ALLOWED_NETWORK_RULES = (E2E_ML_DB.DEFAULT_SCHEMA.E2E_ML_EGRESS_RULE)
    ENABLED = TRUE
    COMMENT = 'E2E ML lab: PyPI / Anaconda / GitHub raw egress';

GRANT USAGE ON INTEGRATION E2E_ML_EXTERNAL_ACCESS TO ROLE E2E_ML_ROLE;

-- -----------------------------------------------------------------------------
-- 4. GPU Compute Pool
--    인스턴스 패밀리는 계정이 위치한 클라우드에 따라 자동으로 선택됩니다:
--      AWS   -> GPU_NV_S   (NVIDIA A10G 1개)
--      Azure -> GPU_NV_SM  (NVIDIA A10 1개)
--      GCP   -> GPU_GCP_NV_L4_1_24G (NVIDIA L4 1개)
--    MIN_NODES = 1로 두어 유휴 비용을 낮게 유지하고, 노트북의 선택 사항인
--    멀티 노드 섹션에서 4개 노드까지 확장합니다. 추가 노드를 미리 띄워 두고 싶다면
--    MIN_NODES = 4로 설정하세요 (확장은 빨라지지만 비용이 늘어납니다).
--    Workspaces 노트북: 사용자마다 노트북 서비스가 노드 1개씩을 차지합니다.
--    한 계정에서 N명이 동시에 실습한다면 MAX_NODES >= N + 3으로 설정하세요.
--    "Invalid instance family" 오류가 나면 해당 리전에서 쓸 수 없는 패밀리입니다.
--    SHOW COMPUTE POOL INSTANCE FAMILIES; 로 사용 가능한 GPU 패밀리를 확인한 뒤
--    아래 CASE 문의 값을 바꾸세요.
-- -----------------------------------------------------------------------------
DECLARE
    region STRING;
    family STRING;
BEGIN
    -- CURRENT_REGION()은 'PUBLIC.AWS_US_WEST_2'처럼 리전 그룹 접두어가 붙을 수 있어 제거
    SELECT SPLIT_PART(CURRENT_REGION(), '.', -1) INTO :region;
    family := CASE
                  WHEN region ILIKE 'AWS%'   THEN 'GPU_NV_S'
                  WHEN region ILIKE 'AZURE%' THEN 'GPU_NV_SM'
                  ELSE 'GPU_GCP_NV_L4_1_24G'
              END;
    EXECUTE IMMEDIATE
        'CREATE COMPUTE POOL IF NOT EXISTS E2E_ML_GPU_POOL
             MIN_NODES = 1
             MAX_NODES = 4
             INSTANCE_FAMILY = ' || family || '
             INITIALLY_SUSPENDED = TRUE
             AUTO_RESUME = TRUE
             AUTO_SUSPEND_SECS = 300
             COMMENT = ''E2E ML lab GPU pool''';
    RETURN 'Compute pool E2E_ML_GPU_POOL ready (region ' || region || ', family ' || family || ')';
END;

GRANT USAGE, MONITOR, OPERATE ON COMPUTE POOL E2E_ML_GPU_POOL TO ROLE E2E_ML_ROLE;

-- -----------------------------------------------------------------------------
-- 5. 데이터베이스 소유권을 실습용 롤에 넘깁니다.
--    스키마를 소유하면 E2E_ML_ROLE이 노트북에 필요한 모든 CREATE 권한을 갖게 됩니다
--    (노트북, 테이블, 다이나믹 테이블/피처 뷰, 데이터셋, 모델, 태그, 모델 모니터,
--    프로시저, 스테이지, 서비스, 이미지 저장소).
-- -----------------------------------------------------------------------------
GRANT OWNERSHIP ON DATABASE E2E_ML_DB TO ROLE E2E_ML_ROLE COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA E2E_ML_DB.DEFAULT_SCHEMA TO ROLE E2E_ML_ROLE COPY CURRENT GRANTS;

-- -----------------------------------------------------------------------------
-- 6. Objects owned by the lab role
-- -----------------------------------------------------------------------------
USE ROLE E2E_ML_ROLE;
USE WAREHOUSE E2E_ML_WH;
USE SCHEMA E2E_ML_DB.DEFAULT_SCHEMA;

CREATE IMAGE REPOSITORY IF NOT EXISTS E2E_ML_IMAGE_REPO;

-- Loads the public demo dataset (Apache-2.0, Snowflake-Labs) into a table.
-- Source: https://github.com/Snowflake-Labs/sfguide-build-end-to-end-ml-workflow-in-snowflake
CREATE OR REPLACE PROCEDURE LOAD_MORTGAGE_DEMO_DATA(
    SOURCE_URL STRING DEFAULT 'https://raw.githubusercontent.com/Snowflake-Labs/sfguide-build-end-to-end-ml-workflow-in-snowflake/main/MORTGAGE_LENDING_DEMO_DATA.csv.zip',
    TARGET_TABLE STRING DEFAULT 'MORTGAGE_LENDING_DEMO_DATA'
)
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python', 'pandas')
HANDLER = 'run'
EXTERNAL_ACCESS_INTEGRATIONS = (E2E_ML_EXTERNAL_ACCESS)
EXECUTE AS OWNER
AS
$$
import io
import urllib.request
import zipfile

import pandas as pd


def run(session, source_url, target_table):
    with urllib.request.urlopen(source_url, timeout=300) as resp:
        payload = resp.read()

    with zipfile.ZipFile(io.BytesIO(payload)) as zf:
        csv_name = next(
            n for n in zf.namelist()
            if n.lower().endswith(".csv") and not n.startswith("__MACOSX")
        )
        with zf.open(csv_name) as f:
            df = pd.read_csv(f)

    df.columns = [c.upper() for c in df.columns]
    session.write_pandas(
        df,
        target_table.upper(),
        auto_create_table=True,
        overwrite=True,
    )
    return f"Loaded {len(df)} rows into {target_table.upper()}"
$$;

CALL LOAD_MORTGAGE_DEMO_DATA();

-- -----------------------------------------------------------------------------
-- 7. Verification (expected: 369,245 rows)
-- -----------------------------------------------------------------------------
SELECT COUNT(*) AS ROW_COUNT, MIN(TS) AS MIN_TS, MAX(TS) AS MAX_TS
FROM E2E_ML_DB.DEFAULT_SCHEMA.MORTGAGE_LENDING_DEMO_DATA;

SHOW COMPUTE POOLS LIKE 'E2E_ML_GPU_POOL';


/*******************************************************************************
 * TEARDOWN - run after the lab to stop all costs (as ACCOUNTADMIN).
 * Uncomment and run.
 * Part 2(MLOps)를 진행했다면 02_SETUP.sql 하단의 정리 구문(E2E_ML_CPU_POOL)도
 * 함께 실행하세요. DAG/Alert/Model Monitor는 아래 DROP DATABASE로 함께 삭제됩니다.
 ******************************************************************************/
-- USE ROLE ACCOUNTADMIN;
-- ALTER COMPUTE POOL E2E_ML_GPU_POOL STOP ALL;
-- DROP COMPUTE POOL IF EXISTS E2E_ML_GPU_POOL;
-- DROP DATABASE IF EXISTS E2E_ML_DB;
-- DROP INTEGRATION IF EXISTS E2E_ML_EXTERNAL_ACCESS;
-- DROP WAREHOUSE IF EXISTS E2E_ML_WH;
-- DROP ROLE IF EXISTS E2E_ML_ROLE;
