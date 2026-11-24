-- =====================================================================
-- Part 2 (MLOps 파이프라인) 사전 설정
-- ---------------------------------------------------------------------
-- 실행 주체: ACCOUNTADMIN (또는 계정 권한을 부여할 수 있는 롤)
-- 실행 시점: Part 1 노트북(01_E2E_ML_WORKFLOW.ipynb)을 끝낸 뒤, Part 2 노트북 실행 전
--
-- 이 스크립트가 하는 일
--   1. 랩 롤에 Task / Alert 실행 권한 부여 (계정 수준 권한)
--   2. ML Job(재학습)을 돌릴 작은 CPU 컴퓨트 풀 생성
--      - 노트북이 쓰는 GPU 풀과 분리해 노드 경합과 비용을 줄임
--   3. 스키마에 Task / Alert / Stage 생성 권한 부여
--
-- 아래 변수는 Part 1 01_SETUP.sql 에서 사용한 이름과 같아야 합니다.
-- =====================================================================
USE ROLE ACCOUNTADMIN;

SET LAB_ROLE      = 'E2E_ML_ROLE';
SET LAB_DB        = 'E2E_ML_DB';
SET LAB_SCHEMA    = 'E2E_ML_DB.DEFAULT_SCHEMA';
SET LAB_WH        = 'E2E_ML_WH';
SET JOB_POOL      = 'E2E_ML_CPU_POOL';

-- ---------------------------------------------------------------------
-- 1. 계정 수준 권한
-- ---------------------------------------------------------------------
-- Task Graph(DAG)를 실행하려면 EXECUTE TASK 권한이 필요
GRANT EXECUTE TASK ON ACCOUNT TO ROLE IDENTIFIER($LAB_ROLE);
-- 드리프트 Alert를 만들고 실행하려면 EXECUTE ALERT 권한이 필요
GRANT EXECUTE ALERT ON ACCOUNT TO ROLE IDENTIFIER($LAB_ROLE);
-- 모델 모니터 함수(SNOWFLAKE.ALERT.*)를 Alert 안에서 사용할 때 필요
GRANT DATABASE ROLE SNOWFLAKE.ALERT_VIEWER TO ROLE IDENTIFIER($LAB_ROLE);

-- ---------------------------------------------------------------------
-- 2. ML Job 전용 CPU 컴퓨트 풀
-- ---------------------------------------------------------------------
-- 재학습 작업(@remote ML Job)이 실행되는 풀. 작업이 없으면 5분 뒤 자동 일시 중지.
CREATE COMPUTE POOL IF NOT EXISTS IDENTIFIER($JOB_POOL)
  MIN_NODES = 1
  MAX_NODES = 2
  INSTANCE_FAMILY = CPU_X64_S
  AUTO_RESUME = TRUE
  AUTO_SUSPEND_SECS = 300
  COMMENT = 'E2E ML lab Part 2: retraining ML Jobs';

GRANT USAGE, MONITOR ON COMPUTE POOL IDENTIFIER($JOB_POOL) TO ROLE IDENTIFIER($LAB_ROLE);

-- ---------------------------------------------------------------------
-- 3. 스키마 / 웨어하우스 권한 (랩 롤이 스키마 소유자라면 이미 있음 - 중복 부여해도 무해)
-- ---------------------------------------------------------------------
GRANT USAGE ON DATABASE IDENTIFIER($LAB_DB) TO ROLE IDENTIFIER($LAB_ROLE);
GRANT USAGE, CREATE TASK, CREATE ALERT, CREATE STAGE, CREATE TABLE, CREATE PROCEDURE
  ON SCHEMA IDENTIFIER($LAB_SCHEMA) TO ROLE IDENTIFIER($LAB_ROLE);
GRANT USAGE ON WAREHOUSE IDENTIFIER($LAB_WH) TO ROLE IDENTIFIER($LAB_ROLE);

-- ---------------------------------------------------------------------
-- 확인
-- ---------------------------------------------------------------------
SHOW GRANTS TO ROLE IDENTIFIER($LAB_ROLE);
SHOW COMPUTE POOLS LIKE 'E2E_ML_CPU_POOL';

-- ---------------------------------------------------------------------
-- (실습 종료 후) 정리
-- ---------------------------------------------------------------------
-- ALTER COMPUTE POOL E2E_ML_CPU_POOL STOP ALL;
-- DROP COMPUTE POOL IF EXISTS E2E_ML_CPU_POOL;
