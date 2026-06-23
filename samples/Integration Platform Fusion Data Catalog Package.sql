CREATE OR REPLACE PACKAGE APPS.XXIP_DATA_SYNC_PKG
AS
    PROCEDURE ADD_DATA_OBJECT (P_OBJECT_NAME               IN     VARCHAR2,
                               P_TABLE_NAME                IN     VARCHAR2 DEFAULT NULL,
                               P_SYNC_QUERY                IN     CLOB,
                               P_MASTER_DATA_OBJECT_FLAG   IN     VARCHAR2,
                               P_USER                      IN     VARCHAR2,
                               O_STATUS                       OUT VARCHAR2);

    PROCEDURE EDIT_DATA_OBJECT (P_OBJECT_ID NUMBER, O_STATUS OUT VARCHAR2);

    PROCEDURE REBUILD_OBJECT_TABLE (P_OBJECT_ID   IN     NUMBER,
                                    O_STATUS         OUT VARCHAR2);

    PROCEDURE BUILD_OBJECT_TABLE (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2);

    PROCEDURE GET_OBJECT_COLUMNS (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2);

    PROCEDURE DELETE_DATA_OBJECT (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2);

    PROCEDURE SYNC_DATA_OBJECT (P_OBJECT_ID   IN     NUMBER,
                                O_STATUS         OUT VARCHAR2,
                                P_JOB_ID      IN     NUMBER);

    PROCEDURE ADD_DATA_SYNC_JOB (P_OBJECT_ID         IN     NUMBER,
                                 P_INTERVAL_VALUE    IN     NUMBER,
                                 P_BASE_UNIT         IN     VARCHAR2,
                                 P_BY_MONTH          IN     NUMBER,
                                 P_BY_DAY            IN     NUMBER,
                                 P_BY_HOUR           IN     NUMBER,
                                 P_BY_MINUTE         IN     NUMBER,
                                 P_USER              IN     VARCHAR2,
                                 P_PRIM_COLUMNS      IN     VARCHAR2,
                                 P_DATA_CHUNKING     IN     VARCHAR2,
                                 P_FREQUENCY         IN     VARCHAR2,
                                 P_START_DATE        IN     DATE,
                                 P_CHUNK_SIZE        IN     NUMBER,
                                 P_CHUNKS_TO_RETRY   IN     NUMBER,
                                 O_STATUS               OUT VARCHAR2);

    PROCEDURE ENABLE_DATA_SYNC_JOB (P_JOB_ID   IN     NUMBER,
                                    P_USER     IN     VARCHAR2,
                                    P_FLAG     IN     VARCHAR2,
                                    P_CHUNK    IN     VARCHAR2,
                                    O_STATUS      OUT VARCHAR2);

    PROCEDURE DISABLE_DATA_SYNC_JOB (P_JOB_ID   IN     NUMBER,
                                     P_USER     IN     VARCHAR2,
                                     O_STATUS      OUT VARCHAR2);

    PROCEDURE RUN_DATA_SYNC_JOB (P_JOB_ID IN NUMBER, O_STATUS OUT VARCHAR2);

    FUNCTION CALCULATE_NEXT_RUN_DATE (
        P_LAST_RUN_DATE    IN DATE DEFAULT NULL,
        P_INTERVAL_VALUE   IN NUMBER,
        P_BASE_UNIT        IN VARCHAR2,
        P_BY_MONTH         IN NUMBER DEFAULT NULL,
        P_BY_DAY           IN NUMBER DEFAULT NULL,
        P_BY_HOUR          IN NUMBER DEFAULT NULL,
        P_BY_MINUTE        IN NUMBER DEFAULT NULL)
        RETURN DATE;

    PROCEDURE EXECUTE_CHUNK_JOB (P_OBJECT_ID   IN     NUMBER,
                                 P_JOB_ID      IN     NUMBER,
                                 P_RUN_ID      IN     NUMBER,
                                 P_FROM_REC    IN     NUMBER,
                                 P_TO_REC      IN     NUMBER,
                                 P_EXEC_TYPE   IN     VARCHAR2 DEFAULT NULL,
                                 O_STATUS         OUT VARCHAR2);

    PROCEDURE RETEY_FAILED_RUNS (P_OBJECT_ID   IN NUMBER,
                                 P_JOB_ID      IN NUMBER,
                                 P_RUN_ID      IN NUMBER);
END XXIP_DATA_SYNC_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXIP_DATA_SYNC_PKG
AS
    PROCEDURE ADD_DATA_OBJECT (P_OBJECT_NAME               IN     VARCHAR2,
                               P_TABLE_NAME                IN     VARCHAR2 DEFAULT NULL,
                               P_SYNC_QUERY                IN     CLOB,
                               P_MASTER_DATA_OBJECT_FLAG   IN     VARCHAR2,
                               P_USER                      IN     VARCHAR2,
                               O_STATUS                       OUT VARCHAR2)
    IS
        V_TABLE_EXISTS    VARCHAR2 (1) := 'N';
        V_OBJECT_ID       NUMBER := 0;
        V_STATUS          VARCHAR2 (32000) := NULL;
        V_TABLE_CREATED   VARCHAR2 (1) := 'N';
        V_TABLE_NAME      VARCHAR2 (4000) := NULL;
    BEGIN
        BEGIN
            SELECT 'Y'
              INTO V_TABLE_EXISTS
              FROM XXIP_DATA_SYNC_OBJECTS
             WHERE     UPPER (TABLE_NAME) = NVL (UPPER (P_TABLE_NAME), 'X')
                   AND UPPER (REPLACE (OBJECT_NAME, ' ', '')) <>
                       UPPER (REPLACE (P_OBJECT_NAME, ' ', ''));
        EXCEPTION
            WHEN OTHERS
            THEN
                V_TABLE_EXISTS := 'N';
        END;

        IF NVL (V_TABLE_EXISTS, 'Y') = 'N' OR P_TABLE_NAME IS NULL
        THEN
            INSERT INTO XXIP_DATA_SYNC_OBJECTS (OBJECT_NAME,
                                                TABLE_NAME,
                                                SYNC_QUERY,
                                                MASTER_DATA_OBJECT_FLAG,
                                                CREATED_BY,
                                                CREATION_DATE,
                                                LAST_UPDATED_BY,
                                                LAST_UPDATE_DATE)
                 VALUES (P_OBJECT_NAME,
                         P_TABLE_NAME,
                         P_SYNC_QUERY,
                         P_MASTER_DATA_OBJECT_FLAG,
                         P_USER,
                         SYSDATE,
                         P_USER,
                         SYSDATE)
              RETURNING OBJECT_ID
                   INTO V_OBJECT_ID;

            COMMIT;

            IF P_TABLE_NAME IS NULL
            THEN
                UPDATE XXIP_DATA_SYNC_OBJECTS
                   SET TABLE_NAME = 'XXIP_DATA_SYNC_' || V_OBJECT_ID
                 WHERE OBJECT_ID = V_OBJECT_ID;

                COMMIT;
                V_TABLE_NAME := 'XXIP_DATA_SYNC_' || V_OBJECT_ID;
            END IF;

            BUILD_OBJECT_TABLE (P_OBJECT_ID   => V_OBJECT_ID,
                                O_STATUS      => V_STATUS);

            IF V_STATUS = 'SUCCESS'
            THEN
                BEGIN
                    SELECT 'Y'
                      INTO V_TABLE_CREATED
                      FROM ALL_TABLES
                     WHERE     UPPER (TABLE_NAME) =
                               UPPER (NVL (P_TABLE_NAME, V_TABLE_NAME))
                           AND UPPER (OWNER) = 'APPS';
                EXCEPTION
                    WHEN OTHERS
                    THEN
                        V_TABLE_CREATED := 'N';
                        V_STATUS :=
                            'Object Table was not created successfully';
                END;

                IF NVL (V_TABLE_CREATED, 'N') = 'Y'
                THEN
                    GET_OBJECT_COLUMNS (P_OBJECT_ID   => V_OBJECT_ID,
                                        O_STATUS      => V_STATUS);
                END IF;
            ELSE
                DELETE FROM XXIP_DATA_SYNC_OBJECTS
                      WHERE OBJECT_ID = V_OBJECT_ID;

                COMMIT;
            END IF;
        END IF;

        O_STATUS := V_STATUS;
    END ADD_DATA_OBJECT;

    PROCEDURE EDIT_DATA_OBJECT (P_OBJECT_ID NUMBER, O_STATUS OUT VARCHAR2)
    IS
        V_STATUS          VARCHAR2 (32000) := NULL;
        V_TABLE_CREATED   VARCHAR2 (1) := 'N';
    BEGIN
        BUILD_OBJECT_TABLE (P_OBJECT_ID => P_OBJECT_ID, O_STATUS => V_STATUS);

        IF V_STATUS = 'SUCCESS'
        THEN
            BEGIN
                SELECT 'Y'
                  INTO V_TABLE_CREATED
                  FROM ALL_TABLES
                 WHERE     UPPER (TABLE_NAME) =
                           (SELECT UPPER (TABLE_NAME)
                              FROM XXIP_DATA_SYNC_OBJECTS
                             WHERE OBJECT_ID = P_OBJECT_ID)
                       AND UPPER (OWNER) = 'APPS';
            EXCEPTION
                WHEN OTHERS
                THEN
                    V_TABLE_CREATED := 'N';
                    V_STATUS := 'Object Table was not updated successfully';
            END;

            IF NVL (V_TABLE_CREATED, 'N') = 'Y'
            THEN
                GET_OBJECT_COLUMNS (P_OBJECT_ID   => P_OBJECT_ID,
                                    O_STATUS      => V_STATUS);
            END IF;
        ELSE
            --            DELETE FROM XXIP_DATA_SYNC_OBJECTS
            --                  WHERE OBJECT_ID = P_OBJECT_ID;
            --
            --            COMMIT;
            V_STATUS := 'Object Table was not updated successfully';
        END IF;

        O_STATUS := V_STATUS;
    END EDIT_DATA_OBJECT;


    PROCEDURE REBUILD_OBJECT_TABLE (P_OBJECT_ID   IN     NUMBER,
                                    O_STATUS         OUT VARCHAR2)
    IS
        V_QUERY              CLOB := NULL;
        V_TABLE_NAME         VARCHAR2 (255) := NULL;
        V_TABLE_EXISTS       VARCHAR2 (1) := 'N';
        V_STATUS             VARCHAR2 (32000);

        V_TABLE_STATEMENT    VARCHAR2 (32000) := NULL;
        V_GRANTS_STATEMENT   VARCHAR2 (32767) := NULL;

        TYPE V_GRANTS_TBL IS TABLE OF VARCHAR2 (32767);

        V_GRANT_ARRAY        V_GRANTS_TBL := V_GRANTS_TBL ();

        --V_GRANT_ARRAY        DBMS_SQL.varchar2_table;

        CURSOR C_COLUMNS (P_TABLE_NAME VARCHAR2)
        IS
              SELECT COLUMN_ID,
                     COLUMN_NAME,
                     DATA_TYPE,
                     DATA_LENGTH
                FROM XXIP_DATA_SYNC_OBJECT_COLUMNS
               WHERE TABLE_NAME = P_TABLE_NAME
            ORDER BY COLUMN_SEQUENCE;
    BEGIN
        BEGIN
            SELECT SYNC_QUERY, TABLE_NAME
              INTO V_QUERY, V_TABLE_NAME
              FROM XXIP_DATA_SYNC_OBJECTS
             WHERE OBJECT_ID = P_OBJECT_ID;
        EXCEPTION
            WHEN OTHERS
            THEN
                V_TABLE_NAME := NULL;
                V_STATUS := 'Error getting data object';
        END;

        IF V_TABLE_NAME IS NOT NULL
        THEN
            BEGIN
                SELECT 'Y'
                  INTO V_TABLE_EXISTS
                  FROM ALL_TABLES
                 WHERE     OWNER = 'APPS'
                       AND UPPER (TABLE_NAME) = UPPER (V_TABLE_NAME);
            EXCEPTION
                WHEN OTHERS
                THEN
                    V_TABLE_EXISTS := 'N';
            END;

            IF NVL (V_TABLE_EXISTS, 'N') = 'Y'
            THEN
                IF V_GRANT_ARRAY.COUNT > 0
                THEN
                    V_GRANT_ARRAY.DELETE;
                END IF;

                FOR P IN (SELECT *
                            FROM all_tab_privs
                           WHERE TABLE_NAME = V_TABLE_NAME)
                LOOP
                    V_GRANTS_STATEMENT :=
                           'GRANT '
                        || P.PRIVILEGE
                        || ' ON '
                        || V_TABLE_NAME
                        || ' TO '
                        || P.GRANTEE;
                    V_GRANT_ARRAY.EXTEND;
                    V_GRANT_ARRAY (V_GRANT_ARRAY.LAST) := V_GRANTS_STATEMENT;
                END LOOP;

                EXECUTE IMMEDIATE 'DROP TABLE ' || V_TABLE_NAME;
            END IF;


            V_TABLE_STATEMENT := 'CREATE TABLE ' || V_TABLE_NAME || ' (';

            FOR I IN C_COLUMNS (V_TABLE_NAME)
            LOOP
                V_TABLE_STATEMENT :=
                       V_TABLE_STATEMENT
                    || I.COLUMN_NAME
                    || ' '
                    || I.DATA_TYPE
                    || ' '
                    || CASE
                           WHEN SUBSTR (I.DATA_TYPE, 1, 3) = 'VAR'
                           THEN
                               '(' || I.DATA_LENGTH || ')'
                           ELSE
                               ''
                       END;
                V_TABLE_STATEMENT := V_TABLE_STATEMENT || ', ';
            END LOOP;

            V_TABLE_STATEMENT := RTRIM (V_TABLE_STATEMENT, ', ') || ')';

            EXECUTE IMMEDIATE V_TABLE_STATEMENT;

            IF V_GRANT_ARRAY.COUNT > 0
            THEN
                FOR i IN V_GRANT_ARRAY.FIRST .. V_GRANT_ARRAY.LAST
                LOOP
                    EXECUTE IMMEDIATE V_GRANT_ARRAY (I);
                END LOOP;
            END IF;

            V_STATUS := 'SUCCESS';
        ELSE
            O_STATUS := V_STATUS;
        END IF;
    END REBUILD_OBJECT_TABLE;

    PROCEDURE BUILD_OBJECT_TABLE (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2)
    IS
        V_QUERY              CLOB := NULL;
        V_TABLE_NAME         VARCHAR2 (255) := NULL;
        V_TABLE_EXISTS       VARCHAR2 (1) := 'N';
        V_STATUS             VARCHAR2 (32000);
        V_RESULTS            CLOB := NULL;
        V_RESULTS_BLOB       BLOB := NULL;
        V_GRANTS_STATEMENT   VARCHAR2 (32767) := NULL;

        TYPE V_GRANTS_TBL IS TABLE OF VARCHAR2 (32767);

        V_GRANT_ARRAY        V_GRANTS_TBL := V_GRANTS_TBL ();

        --V_GRANT_ARRAY        DBMS_SQL.varchar2_table;

        CURSOR C_COLUMNS (P_RESULTS_BLOB BLOB)
        IS
            SELECT TMP.COLUMN_POSITION,
                   TMP.COLUMN_NAME,
                   TMP.DATA_TYPE,
                   TMP.FORMAT_MASK
              FROM (  SELECT COLUMN_POSITION,
                             DECODE (SUBSTR (COLUMN_NAME, 1, 2),
                                     'C_', SUBSTR (COLUMN_NAME, 3),
                                     COLUMN_NAME)    COLUMN_NAME,
                             DECODE (SUBSTR (DATA_TYPE, 1, 3),
                                     'TIM', 'DATE',
                                     'VAR', 'VARCHAR2 (4000)',
                                     DATA_TYPE)      DATA_TYPE,
                             --'VARCHAR2 (4000)' DATA_TYPE,
                             FORMAT_MASK
                        FROM TABLE (
                                 APEX_DATA_PARSER.GET_COLUMNS (
                                     APEX_DATA_PARSER.DISCOVER (
                                         P_CONTENT     => V_RESULTS_BLOB,
                                         P_FILE_NAME   => 'temp.csv')))
                    ORDER BY COLUMN_POSITION) TMP;

        V_TABLE_STATEMENT    VARCHAR2 (32000) := NULL;
    BEGIN
        BEGIN
            SELECT SYNC_QUERY, TABLE_NAME
              INTO V_QUERY, V_TABLE_NAME
              FROM XXIP_DATA_SYNC_OBJECTS
             WHERE OBJECT_ID = P_OBJECT_ID;
        EXCEPTION
            WHEN OTHERS
            THEN
                V_QUERY := NULL;
                V_TABLE_NAME := NULL;
                V_STATUS := 'Error getting object query';
        END;

        IF V_QUERY IS NOT NULL
        THEN
            V_QUERY :=
                   TO_CLOB ('SELECT * FROM (')
                || V_QUERY
                || TO_CLOB (') WHERE ROWNUM <= 1000');
            XXFDH_UTILITIES_DIRECT_PKG.RUN_QUERY (P_QUERY     => V_QUERY,
                                                  P_RESULTS   => V_RESULTS,
                                                  P_STATUS    => V_STATUS);

            IF V_RESULTS IS NOT NULL
            THEN
                BEGIN
                    SELECT 'Y'
                      INTO V_TABLE_EXISTS
                      FROM ALL_TABLES
                     WHERE     OWNER = 'APPS'
                           AND UPPER (TABLE_NAME) = UPPER (V_TABLE_NAME);
                EXCEPTION
                    WHEN OTHERS
                    THEN
                        V_TABLE_EXISTS := 'N';
                END;

                IF NVL (V_TABLE_EXISTS, 'N') = 'Y'
                THEN
                    IF V_GRANT_ARRAY.COUNT > 0
                    THEN
                        V_GRANT_ARRAY.DELETE;
                    END IF;


                    FOR P IN (SELECT *
                                FROM all_tab_privs
                               WHERE TABLE_NAME = V_TABLE_NAME)
                    LOOP
                        V_GRANTS_STATEMENT :=
                               'GRANT '
                            || P.PRIVILEGE
                            || ' ON '
                            || V_TABLE_NAME
                            || ' TO '
                            || P.GRANTEE;
                        V_GRANT_ARRAY.EXTEND;
                        V_GRANT_ARRAY (V_GRANT_ARRAY.LAST) :=
                            V_GRANTS_STATEMENT;
                    END LOOP;


                    EXECUTE IMMEDIATE 'DROP TABLE ' || V_TABLE_NAME;

                    DELETE FROM XXIP_DATA_SYNC_OBJECT_COLUMNS
                          WHERE TABLE_NAME = V_TABLE_NAME;

                    COMMIT;
                END IF;

                UPDATE XXIP_DATA_SYNC_OBJECTS
                   SET Q_RES = V_RESULTS
                 WHERE OBJECT_ID = P_OBJECT_ID;

                COMMIT;

                V_RESULTS_BLOB :=
                    APEX_UTIL.CLOB_TO_BLOB (P_CLOB      => V_RESULTS,
                                            P_CHARSET   => 'AL32UTF8');

                UPDATE XXIP_DATA_SYNC_OBJECTS
                   SET Q_RES_BLOB = V_RESULTS_BLOB
                 WHERE OBJECT_ID = P_OBJECT_ID;

                COMMIT;
                V_TABLE_STATEMENT :=
                    'CREATE TABLE ' || V_TABLE_NAME || ' (';

                FOR I IN C_COLUMNS (V_RESULTS_BLOB)
                LOOP
                    V_TABLE_STATEMENT :=
                           V_TABLE_STATEMENT
                        || I.COLUMN_NAME
                        || ' '
                        || I.DATA_TYPE
                        || ', ';
                END LOOP;

                V_TABLE_STATEMENT := RTRIM (V_TABLE_STATEMENT, ', ') || ')';

                EXECUTE IMMEDIATE V_TABLE_STATEMENT;

                IF V_GRANT_ARRAY.COUNT > 0
                THEN
                    FOR i IN V_GRANT_ARRAY.FIRST .. V_GRANT_ARRAY.LAST
                    LOOP
                        EXECUTE IMMEDIATE V_GRANT_ARRAY (I);
                    END LOOP;
                END IF;

                V_STATUS := 'SUCCESS';
            ELSIF V_RESULTS IS NULL
            THEN
                V_STATUS :=
                    'The provided Query returned no rows to build the object table';
            END IF;
        END IF;

        O_STATUS := V_STATUS;
    END BUILD_OBJECT_TABLE;

    PROCEDURE GET_OBJECT_COLUMNS (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2)
    IS
        V_TABLE_NAME   VARCHAR2 (255) := NULL;
        V_USER         VARCHAR2 (255) := NULL;
        V_STATUS       VARCHAR2 (32000) := NULL;

        CURSOR C_COLUMNS (P_TABLE_NAME VARCHAR2)
        IS
              SELECT COLUMN_ID,
                     COLUMN_NAME,
                     DATA_TYPE,
                     DATA_LENGTH
                FROM SYS.ALL_TAB_COLUMNS
               WHERE UPPER (TABLE_NAME) = (P_TABLE_NAME) AND OWNER = 'APPS'
            ORDER BY COLUMN_ID;
    BEGIN
        BEGIN
            SELECT TABLE_NAME, LAST_UPDATED_BY
              INTO V_TABLE_NAME, V_USER
              FROM XXIP_DATA_SYNC_OBJECTS
             WHERE OBJECT_ID = P_OBJECT_ID;
        EXCEPTION
            WHEN OTHERS
            THEN
                V_TABLE_NAME := NULL;
        END;

        IF V_TABLE_NAME IS NOT NULL
        THEN
            FOR I IN C_COLUMNS (V_TABLE_NAME)
            LOOP
                INSERT INTO XXIP_DATA_SYNC_OBJECT_COLUMNS (OBJECT_ID,
                                                           TABLE_NAME,
                                                           COLUMN_NAME,
                                                           COLUMN_SEQUENCE,
                                                           DATA_TYPE,
                                                           DATA_LENGTH,
                                                           CREATED_BY,
                                                           CREATION_DATE,
                                                           LAST_UPDATED_BY,
                                                           LAST_UPDATE_DATE,
                                                           TIME_ZONE_FLAG)
                         VALUES (
                                    P_OBJECT_ID,
                                    V_TABLE_NAME,
                                    I.COLUMN_NAME,
                                    I.COLUMN_ID,
                                    I.DATA_TYPE,
                                    I.DATA_LENGTH,
                                    V_USER,
                                    SYSDATE,
                                    V_USER,
                                    SYSDATE,
                                    CASE
                                        WHEN I.DATA_TYPE = 'DATE' THEN 'Y'
                                        ELSE NULL
                                    END);

                COMMIT;
                V_STATUS := 'SUCCESS';
            END LOOP;
        ELSIF V_TABLE_NAME IS NULL
        THEN
            V_STATUS := 'Error getting table name';
        END IF;

        O_STATUS := V_STATUS;
    END GET_OBJECT_COLUMNS;

    PROCEDURE DELETE_DATA_OBJECT (P_OBJECT_ID   IN     NUMBER,
                                  O_STATUS         OUT VARCHAR2)
    IS
        V_TABLE_NAME   VARCHAR2 (30);

        CURSOR C_JOBS IS
            SELECT JJ.JOB_ID, JJ.JOB_NAME
              FROM XXIP_DATA_SYNC_JOBS JJ
             WHERE JJ.OBJECT_ID = P_OBJECT_ID;

        CURSOR C_TABLE (P_TABLE_NAME IN VARCHAR2)
        IS
            SELECT TABLE_NAME
              FROM ALL_TABLES
             WHERE TABLE_NAME = P_TABLE_NAME;

        V_JOB_COUNT    NUMBER;
    BEGIN
        BEGIN
            SELECT TABLE_NAME
              INTO V_TABLE_NAME
              FROM XXIP_DATA_SYNC_OBJECTS
             WHERE OBJECT_ID = P_OBJECT_ID;
        EXCEPTION
            WHEN OTHERS
            THEN
                V_TABLE_NAME := NULL;
        END;

        FOR I IN C_JOBS
        LOOP
            SELECT COUNT (1)
              INTO V_JOB_COUNT
              FROM DBA_SCHEDULER_JOBS
             WHERE UPPER (JOB_NAME) = UPPER (I.JOB_NAME);

            IF V_JOB_COUNT > 0
            THEN
                DBMS_SCHEDULER.DROP_JOB (JOB_NAME => I.JOB_NAME, FORCE => TRUE);
            END IF;
        END LOOP;

        DELETE FROM XXIP_DATA_SYNC_BATCH_RUNS
              WHERE OBJECT_ID = P_OBJECT_ID;

        DELETE FROM XXIP_DATA_SYNC_JOB_RUNS
              WHERE OBJECT_ID = P_OBJECT_ID;

        DELETE FROM XXIP_DATA_SYNC_JOBS
              WHERE OBJECT_ID = P_OBJECT_ID;

        DELETE FROM XXIP_DATA_SYNC_OBJECT_COLUMNS
              WHERE OBJECT_ID = P_OBJECT_ID;

        DELETE FROM XXIP_DATA_SYNC_OBJECTS
              WHERE OBJECT_ID = P_OBJECT_ID;

        COMMIT;

        IF V_TABLE_NAME IS NOT NULL
        THEN
            FOR I IN C_TABLE (V_TABLE_NAME)
            LOOP
                EXECUTE IMMEDIATE 'DROP TABLE ' || I.TABLE_NAME;
            END LOOP;
        END IF;

        COMMIT;
        O_STATUS := 'SUCCESS';
    EXCEPTION
        WHEN OTHERS
        THEN
            O_STATUS :=
                   'Error ->>'
                || DBMS_UTILITY.FORMAT_ERROR_STACK
                || ' - '
                || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
    END DELETE_DATA_OBJECT;

    PROCEDURE SYNC_DATA_OBJECT (P_OBJECT_ID   IN     NUMBER,
                                O_STATUS         OUT VARCHAR2,
                                P_JOB_ID      IN     NUMBER)
    IS
        CURSOR C_OBJECT_DETAILS IS
            SELECT A.OBJECT_ID,
                   A.OBJECT_NAME,
                   A.TABLE_NAME,
                   A.SYNC_QUERY,
                   A.MASTER_DATA_OBJECT_FLAG,
                   A.CREATED_BY,
                   B.JOB_ID,
                   B.JOB_NAME,
                   B.ENABLED_FLAG,
                   B.CREATION_DATE,
                   B.LAST_UPDATED_BY,
                   B.LAST_UPDATE_DATE,
                   B.LAST_RUN_DATE,
                   B.LAST_SUCCESS_RUN_DATE,
                   B.NEXT_RUN_DATE,
                   B.INTERVAL_VALUE,
                   B.BASE_UNIT,
                   B.BY_MONTH,
                   B.BY_DAY,
                   B.BY_HOUR,
                   B.BY_MINUTE,
                   B.DATA_CHUNKING,
                   B.OBJECT_PRIM_COLUMN,
                   B.CHUNKS_TO_RETRY,
                   B.CHUNK_SIZE
              FROM XXIP_DATA_SYNC_OBJECTS A, XXIP_DATA_SYNC_JOBS B
             WHERE     A.OBJECT_ID = P_OBJECT_ID
                   AND A.OBJECT_ID = B.OBJECT_ID
                   AND B.JOB_ID = P_JOB_ID;

        CURSOR C_OBJECT_COLUMNS IS
              SELECT COLUMN_NAME,
                     DATA_TYPE,
                     COLUMN_SEQUENCE,
                     'COL' || LPAD (TO_CHAR (COLUMN_SEQUENCE), 3, '0')
                         RESULTS_COLUMN,
                     TIME_ZONE_FLAG
                FROM XXIP_DATA_SYNC_OBJECT_COLUMNS
               WHERE OBJECT_ID = P_OBJECT_ID
            ORDER BY COLUMN_SEQUENCE;



        CURSOR J_CUR IS
            SELECT JJ.JOB_ID,
                   JJ.OBJECT_ID,
                   JJ.JOB_NAME,
                   JJ.ENABLED_FLAG,
                   JJ.LAST_RUN_DATE,
                   JJ.LAST_SUCCESS_RUN_DATE,
                   JJ.NEXT_RUN_DATE,
                   JJ.INTERVAL_VALUE,
                   JJ.BASE_UNIT,
                   JJ.BY_MONTH,
                   JJ.BY_DAY,
                   JJ.BY_HOUR,
                   JJ.BY_MINUTE,
                   JJ.FREQUENCY
              FROM XXIP_DATA_SYNC_JOBS JJ
             WHERE JJ.ENABLED_FLAG = 'Y' AND JJ.JOB_ID = P_JOB_ID;

        --        CURSOR R_CUR (P_PARENT_RUN_ID IN NUMBER)
        --        IS
        --            SELECT *
        --              FROM XXIP_DATA_SYNC_BATCH_RUNS R
        --             WHERE     R.PARENT_RUN_ID = P_PARENT_RUN_ID
        --                   AND R.RUN_STATUS = 'NO RESULT FROM FUSION';


        V_RESULTS              CLOB;
        V_QUERY                CLOB;
        V_RESULTS_BLOB         BLOB;
        V_COUNT_RESULTS_BLOB   BLOB;
        V_STATUS               VARCHAR2 (32000) := NULL;
        V_INSERT_STATEMENT     VARCHAR2 (32000) := NULL;
        V_STATEMENT            VARCHAR2 (32000) := NULL;
        V_TABLE_COLUMNS        VARCHAR2 (32000) := NULL;
        V_RESULTS_COLUMNS      VARCHAR2 (32000) := NULL;
        V_RUN_ID               NUMBER;
        V_BATCH_RUN_ID         NUMBER;
        V_CHCEK_JOB            NUMBER := 0;

        V_ERR_BATCH_COUNT      NUMBER := 0;
        V_SUCC_BATCH_COUNT     NUMBER := 0;
        V_TOT_BATCH_COUNT      NUMBER := 0;

        V_MIN                  NUMBER := 1;
        V_MAX                  NUMBER := 0;
        V_COUNTER              NUMBER := 0;
        v_max_row_count        NUMBER := 0;
        V_TMP_QUERY            CLOB;
        V_SEQ                  NUMBER := 0;
        V_JOB_COUNT NUMBER := 0;

        V_FAILED_EXISTS        VARCHAR2 (50) := 'FALSE';
    BEGIN
        FOR I IN C_OBJECT_DETAILS
        LOOP
            IF I.SYNC_QUERY IS NOT NULL
            THEN

                INSERT INTO XXIP_DATA_SYNC_JOB_RUNS (
                                JOB_ID,
                                OBJECT_ID,
                                RUN_START_DATE,
                                RUN_COMPLETION_DATE,
                                CREATED_BY,
                                CREATION_DATE,
                                LAST_UPDATED_BY,
                                LAST_UPDATE_DATE,
                                RUN_STATUS,
                                STATUS_MSG)
                     VALUES (I.JOB_ID,
                             I.OBJECT_ID,
                             SYSDATE,
                             NULL,
                             I.CREATED_BY,
                             SYSDATE,
                             I.LAST_UPDATED_BY,
                             SYSDATE,
                             'RUNNING',
                             'RUNNING')
                  RETURNING RUN_ID
                       INTO V_RUN_ID;

                COMMIT;
                
                V_TMP_QUERY :=
                    'SELECT /*+ PARALLEL(10) */ COUNT (1) FROM (' || I.SYNC_QUERY || ') TMP';

                DBMS_LOB.CREATETEMPORARY (V_RESULTS, TRUE);
                DBMS_LOB.CREATETEMPORARY (LOB_LOC   => V_COUNT_RESULTS_BLOB,
                                          CACHE     => TRUE,
                                          DUR       => DBMS_LOB.SESSION);
                XXFDH_UTILITIES_DIRECT_PKG.RUN_QUERY (
                    P_QUERY     => V_TMP_QUERY,
                    P_RESULTS   => V_RESULTS,
                    P_STATUS    => V_STATUS);

                V_COUNT_RESULTS_BLOB :=
                    APEX_UTIL.CLOB_TO_BLOB (P_CLOB      => V_RESULTS,
                                            P_CHARSET   => 'AL32UTF8');


                SELECT COL001
                  INTO V_MAX_ROW_COUNT
                  FROM TABLE (
                           APEX_DATA_PARSER.PARSE (
                               P_CONTENT     => V_COUNT_RESULTS_BLOB,
                               P_FILE_TYPE   => 2))
                 WHERE LINE_NUMBER > 1;

                UPDATE XXIP_DATA_SYNC_JOB_RUNS R
                   SET COUNT_OF_REC = V_MAX_ROW_COUNT,
                       LAST_UPDATE_DATE = SYSDATE
                 WHERE R.RUN_ID = V_RUN_ID;

                COMMIT;

                DBMS_LOB.FREETEMPORARY (V_COUNT_RESULTS_BLOB);
                DBMS_LOB.FREETEMPORARY (V_RESULTS);

                --                    V_STATEMENT := 'SELECT COL001
                --                      FROM TABLE (
                --                               APEX_DATA_PARSER.PARSE (
                --                                   P_CONTENT     => :1,
                --                                   P_FILE_TYPE   => 2))
                --                     WHERE LINE_NUMBER > 1';
                --
                --                     EXECUTE IMMEDIATE V_STATEMENT INTO V_MAX_ROW_COUNT USING V_COUNT_RESULTS_BLOB;

                --                                    XXIP_DEBUG ('CHUKING ---1',
                --                                                'v_max_row_count = ' || v_max_row_count);


                EXECUTE IMMEDIATE 'TRUNCATE TABLE ' || I.TABLE_NAME;

                V_TABLE_COLUMNS := NULL;

                FOR J IN C_OBJECT_COLUMNS
                LOOP
                    V_TABLE_COLUMNS :=
                        V_TABLE_COLUMNS || ', ' || J.COLUMN_NAME;
                    V_RESULTS_COLUMNS :=
                           V_RESULTS_COLUMNS
                        || ', '
                        || CASE
                               WHEN J.DATA_TYPE <> 'DATE'
                               THEN
                                   J.RESULTS_COLUMN
                               WHEN     J.DATA_TYPE = 'DATE'
                                    AND NVL (J.TIME_ZONE_FLAG, 'Y') = 'Y'
                               THEN
                                      'CASE WHEN '
                                   || J.RESULTS_COLUMN
                                   || ' IS NULL OR UPPER('
                                   || J.RESULTS_COLUMN
                                   || ') = ''NULL'' THEN NULL ELSE TO_DATE (TO_CHAR (TO_TIMESTAMP_TZ ('
                                   || J.RESULTS_COLUMN
                                   || ' , ''RRRR/MM/DD"T"HH24:MI:SS.FF3TZH:TZM'') , ''RRRR/MM/DD HH24:MI:SS'') , ''RRRR/MM/DD HH24:MI:SS'') END '
                               ELSE
                                      'CASE WHEN '
                                   || J.RESULTS_COLUMN
                                   || ' IS NULL OR UPPER('
                                   || J.RESULTS_COLUMN
                                   || ') = ''NULL'' THEN NULL ELSE TO_DATE(SUBSTR('
                                   || J.RESULTS_COLUMN
                                   || ' , 1 , 10) , ''RRRR/MM/DD'') END '
                           END;
                END LOOP;

                V_TABLE_COLUMNS := SUBSTR (V_TABLE_COLUMNS, 3);
                V_RESULTS_COLUMNS := SUBSTR (V_RESULTS_COLUMNS, 3);
                
               V_JOB_COUNT :=  CEIL (V_MAX_ROW_COUNT/I.CHUNK_SIZE);

                WHILE V_MAX < V_MAX_ROW_COUNT --999999999999                  --19139544
                LOOP
                    V_COUNTER := V_COUNTER + 1;

                    IF V_MAX = 0
                    THEN
                        --XXIP_DEBUG ('--- CHUNCKING1 --', 'COUNT OF v_max_row_count = '|| v_max_row_count);

                        V_MIN := 1;
                        V_MAX := I.CHUNK_SIZE;

--                        V_QUERY :=
--                               'SELECT *
--  FROM (SELECT /*+ PARALLEL(10) FIRST_ROWS('||I.CHUNK_SIZE||') */
--               a.*, ROWNUM rnum
--          FROM (  SELECT /*+ PARALLEL(10) FIRST_ROWS('||I.CHUNK_SIZE||') */
--                         TMP.*
--                    FROM ('
--                            || I.SYNC_QUERY
--                            || ')
--                         TMP
--                ORDER BY '
--                            || I.OBJECT_PRIM_COLUMN
--                            || ') A
--         WHERE ROWNUM <= '
--                            || V_MAX
--                            || ')
-- WHERE rnum >= '
--                            || V_MIN;


V_QUERY := TO_CLOB('SELECT /*+ PARALLEL(10) */ TMP.*
                     FROM ('
                            || I.SYNC_QUERY
                            || ')
                         TMP 
                WHERE ORA_HASH( '
                            || REPLACE(I.OBJECT_PRIM_COLUMN, ',', ' || ''-'' || ')
                            || ', ' || (V_JOB_COUNT - 1) || ') = ' || (V_COUNTER - 1));
                    ELSE
                        --XXIP_DEBUG ('--- CHUNCKING2 --', 'COUNT OF v_max_row_count = '|| v_max_row_count);
                        V_MIN := V_MAX + 1;
                        V_MAX :=
                            LEAST (V_MIN + I.CHUNK_SIZE, V_MAX_ROW_COUNT);
                        --                        XXIP_DEBUG ('--- CHUNCKING --', 'COUNT OF V_MIN = '|| V_MIN);
                        --                        XXIP_DEBUG ('--- CHUNCKING --', 'COUNT OF V_MAX = '|| V_MAX);
--
--                        V_QUERY :=
--                               'SELECT *
--  FROM (SELECT /*+ PARALLEL(10) FIRST_ROWS('||I.CHUNK_SIZE||') */
--               a.*, ROWNUM rnum
--          FROM (  SELECT /*+ PARALLEL(10) FIRST_ROWS('||I.CHUNK_SIZE||') */
--                         TMP.*
--                    FROM ('
--                            || I.SYNC_QUERY
--                            || ')
--                         TMP
--                ORDER BY '
--                            || I.OBJECT_PRIM_COLUMN
--                            || ') A
--         WHERE ROWNUM <= '
--                            || V_MAX
--                            || ')
-- WHERE rnum >= '
--                            || V_MIN;
                            
                  V_QUERY := TO_CLOB('SELECT /*+ PARALLEL(10) */ TMP.*
 
                    FROM ('
                            || I.SYNC_QUERY
                            || ')
                         TMP
                WHERE ORA_HASH('
                            || REPLACE(I.OBJECT_PRIM_COLUMN, ',', ' || ''-'' || ')
                            || ', ' || (V_JOB_COUNT - 1) || ') = ' || (V_COUNTER - 1));          
                            
                    END IF;


                    --XXIP_DEBUG ('CHUKING ---2',
                    --                                                'V_QUERY = ' || V_QUERY);
                    --                                                XXIP_DEBUG ('CHUKING ---2',
                    --                                                'V_QUERY = ' || V_QUERY);



                    --V_QUERY := REPLACE (V_QUERY, '''', '''''');

                    FOR J IN J_CUR
                    LOOP
                        INSERT INTO XXIP_DATA_SYNC_BATCH_RUNS (
                                        PARENT_RUN_ID,
                                        JOB_ID,
                                        OBJECT_ID,
                                        QUERY_STR,
                                        FROM_REC,
                                        TO_REC,
                                        RUN_START_DATE,
                                        CREATION_DATE)
                             VALUES (V_RUN_ID,
                                     J.JOB_ID,
                                     J.OBJECT_ID,
                                     V_QUERY,
                                     V_MIN,
                                     V_MAX,
                                     SYSDATE,
                                     SYSDATE)
                          RETURNING RUN_ID
                               INTO V_BATCH_RUN_ID;

                        COMMIT;

                        V_SEQ := V_SEQ + 1; --XXIP_SYNC_TMP_COUNT_SEQ.NEXTVAL;

                        DBMS_SCHEDULER.CREATE_JOB (
                            JOB_NAME     => J.JOB_NAME || '_' || TO_CHAR (V_SEQ),
                            JOB_CLASS    => 'DEFAULT_JOB_CLASS',
                            JOB_TYPE     => 'PLSQL_BLOCK',
                            START_DATE   => SYSDATE,
                            --repeat_interval   => V_FREQ,
                            JOB_ACTION   =>
                                   'DECLARE S VARCHAR2(32000); BEGIN XXIP_DATA_SYNC_PKG.EXECUTE_CHUNK_JOB (P_OBJECT_ID =>'''
                                || J.OBJECT_ID
                                || ''', P_RUN_ID =>'''
                                || V_BATCH_RUN_ID
                                || ''' , P_FROM_REC =>'''
                                || V_MIN
                                || ''' , P_TO_REC =>'''
                                || V_MAX
                                || ''' , O_STATUS => S'
                                || ' , P_JOB_ID => '
                                || J.JOB_ID
                                || ' ); END;',
                            COMMENTS     =>
                                J.JOB_NAME || '_' || TO_CHAR (V_SEQ),
                            AUTO_DROP    => TRUE,
                            ENABLED      => TRUE);
                    END LOOP;
                END LOOP;

                --                XXIP_DEBUG ('CHUKING ---2',
                --                                                'After loop');



                --                    SELECT COUNT (1)
                --                      INTO V_COUNTER
                --                      FROM XXIP_DATA_SYNC_BATCH_RUNS R
                --                     WHERE R.PARENT_RUN_ID = V_RUN_ID;

                --                    IF V_COUNTER > 0
                --                    THEN
                --                        V_FAILED_EXISTS := 'TRUE';
                --
                --                        SELECT COUNT (1)
                --                          INTO V_COUNTER
                --                          FROM XXIP_DATA_SYNC_BATCH_RUNS R
                --                         WHERE     R.PARENT_RUN_ID = V_RUN_ID
                --                               AND R.STATUS_MSG =
                --                                   'All child runs completed successfully';
                --                    ELSE
                --                        V_FAILED_EXISTS := 'FALSE';
                --                    END IF;



                --                    IF    (V_COUNTER > 0 AND V_FAILED_EXISTS = 'TRUE')
                --                       OR V_FAILED_EXISTS = 'FALSE'
                --                    THEN


                UPDATE XXIP_DATA_SYNC_JOBS
                   SET LAST_UPDATE_DATE = SYSDATE,
                       LAST_RUN_DATE = SYSDATE,
                       LAST_SUCCESS_RUN_DATE = SYSDATE,
                       NEXT_RUN_DATE =
                           CALCULATE_NEXT_RUN_DATE (
                               P_LAST_RUN_DATE    => SYSDATE,
                               P_INTERVAL_VALUE   => I.INTERVAL_VALUE,
                               P_BASE_UNIT        => I.BASE_UNIT,
                               P_BY_MONTH         => I.BY_MONTH,
                               P_BY_DAY           => I.BY_DAY,
                               P_BY_HOUR          => I.BY_HOUR,
                               P_BY_MINUTE        => I.BY_MINUTE)
                 WHERE OBJECT_ID = P_OBJECT_ID;

                COMMIT;

                LOOP
                    SELECT COUNT (BR.RUN_ID)     TOT_BATCH_COUNT
                      INTO V_TOT_BATCH_COUNT
                      FROM XXIP_DATA_SYNC_BATCH_RUNS  BR,
                           XXIP_DATA_SYNC_JOB_RUNS    R,
                           XXIP_DATA_SYNC_OBJECTS     O,
                           XXIP_DATA_SYNC_JOBS        JJ
                     WHERE     R.OBJECT_ID = O.OBJECT_ID
                           AND BR.PARENT_RUN_ID = R.RUN_ID
                           AND JJ.JOB_ID = R.JOB_ID
                           AND JJ.JOB_ID = BR.JOB_ID
                           AND BR.RUN_STATUS IS NOT NULL
                           AND R.RUN_ID = V_RUN_ID;

                    SELECT COUNT (BR.RUN_ID)     TOT_BATCH_COUNT
                      INTO V_SUCC_BATCH_COUNT
                      FROM XXIP_DATA_SYNC_BATCH_RUNS  BR,
                           XXIP_DATA_SYNC_JOB_RUNS    R,
                           XXIP_DATA_SYNC_OBJECTS     O,
                           XXIP_DATA_SYNC_JOBS        JJ
                     WHERE     R.OBJECT_ID = O.OBJECT_ID
                           AND BR.PARENT_RUN_ID = R.RUN_ID
                           AND JJ.JOB_ID = R.JOB_ID
                           AND JJ.JOB_ID = BR.JOB_ID
                           AND BR.RUN_STATUS = 'SUCCESS'
                           AND R.RUN_ID = V_RUN_ID;

                    SELECT COUNT (BR.RUN_ID)     TOT_BATCH_COUNT
                      INTO V_ERR_BATCH_COUNT
                      FROM XXIP_DATA_SYNC_BATCH_RUNS  BR,
                           XXIP_DATA_SYNC_JOB_RUNS    R,
                           XXIP_DATA_SYNC_OBJECTS     O,
                           XXIP_DATA_SYNC_JOBS        JJ
                     WHERE     R.OBJECT_ID = O.OBJECT_ID
                           AND BR.PARENT_RUN_ID = R.RUN_ID
                           AND JJ.JOB_ID = R.JOB_ID
                           AND JJ.JOB_ID = BR.JOB_ID
                           AND BR.RUN_STATUS = 'ERROR'
                           AND R.RUN_ID = V_RUN_ID;

                    IF     V_TOT_BATCH_COUNT = V_COUNTER
                       AND V_SUCC_BATCH_COUNT = V_TOT_BATCH_COUNT
                    THEN
                        UPDATE XXIP_DATA_SYNC_JOB_RUNS R
                           SET R.RUN_STATUS = 'SUCCESS',
                               R.STATUS_MSG = 'SUCCESS',
                               R.LAST_UPDATE_DATE = SYSDATE,
                               R.RUN_COMPLETION_DATE = SYSDATE
                         WHERE RUN_ID = V_RUN_ID;

                        COMMIT;

                        UPDATE XXIP_DATA_SYNC_JOBS
                           SET LAST_UPDATE_DATE = SYSDATE,
                               LAST_RUN_DATE = SYSDATE,
                               LAST_SUCCESS_RUN_DATE = SYSDATE,
                               NEXT_RUN_DATE =
                                   CALCULATE_NEXT_RUN_DATE (
                                       P_LAST_RUN_DATE    => SYSDATE,
                                       P_INTERVAL_VALUE   => I.INTERVAL_VALUE,
                                       P_BASE_UNIT        => I.BASE_UNIT,
                                       P_BY_MONTH         => I.BY_MONTH,
                                       P_BY_DAY           => I.BY_DAY,
                                       P_BY_HOUR          => I.BY_HOUR,
                                       P_BY_MINUTE        => I.BY_MINUTE)
                         WHERE OBJECT_ID = P_OBJECT_ID;

                        COMMIT;

                        EXIT;
                    END IF;

                    IF     V_TOT_BATCH_COUNT = V_COUNTER
                       AND V_ERR_BATCH_COUNT > 0
                    THEN
                        UPDATE XXIP_DATA_SYNC_JOB_RUNS
                           SET RUN_COMPLETION_DATE = SYSDATE,
                               LAST_UPDATE_DATE = SYSDATE,
                               RUN_STATUS = 'ERROR',
                               STATUS_MSG = 'PARTIALLY LOADED .. RETRYING'
                         WHERE RUN_ID = V_RUN_ID;

                        COMMIT;

                        UPDATE XXIP_DATA_SYNC_JOBS
                           SET LAST_UPDATE_DATE = SYSDATE,
                               LAST_RUN_DATE = SYSDATE,
                               LAST_SUCCESS_RUN_DATE = SYSDATE,
                               NEXT_RUN_DATE =
                                   CALCULATE_NEXT_RUN_DATE (
                                       P_LAST_RUN_DATE    => SYSDATE,
                                       P_INTERVAL_VALUE   => I.INTERVAL_VALUE,
                                       P_BASE_UNIT        => I.BASE_UNIT,
                                       P_BY_MONTH         => I.BY_MONTH,
                                       P_BY_DAY           => I.BY_DAY,
                                       P_BY_HOUR          => I.BY_HOUR,
                                       P_BY_MINUTE        => I.BY_MINUTE)
                         WHERE OBJECT_ID = P_OBJECT_ID;

                        COMMIT;

                        DBMS_SCHEDULER.CREATE_JOB (
                            job_name          => I.JOB_NAME || '_MR' || V_RUN_ID,
                            start_date        => SYSDATE,
                            repeat_interval   => NULL,
                            end_date          => NULL,
                            job_class         => 'DEFAULT_JOB_CLASS',
                            job_type          => 'PLSQL_BLOCK',
                            job_action        =>
                                   'BEGIN XXIP_DATA_SYNC_PKG.RETEY_FAILED_RUNS (P_OBJECT_ID => '''
                                || I.OBJECT_ID
                                || ''',
                                 P_JOB_ID => '''
                                || I.JOB_ID
                                || ''',
                                 P_RUN_ID =>'''
                                || V_RUN_ID
                                || '''); END;',
                            comments          =>
                                I.JOB_NAME || '_MR' || V_RUN_ID,
                            AUTO_DROP         => TRUE,
                            ENABLED           => TRUE);

                        EXIT;
                    END IF;
                END LOOP;
            --                    ELSE
            --                        UPDATE APPS.XXIP_DATA_SYNC_JOB_RUNS
            --                           SET RUN_COMPLETION_DATE = SYSDATE,
            --                               LAST_UPDATE_DATE = SYSDATE,
            --                               RUN_STATUS = 'ERROR',
            --                               STATUS_MSG = 'PARTIALLY LOADED'
            --                         WHERE RUN_ID = V_RUN_ID;
            --
            --                        COMMIT;
            --
            --                        UPDATE APPS.XXIP_DATA_SYNC_JOBS
            --                           SET LAST_UPDATE_DATE = SYSDATE,
            --                               LAST_RUN_DATE = SYSDATE,
            --                               LAST_SUCCESS_RUN_DATE = SYSDATE,
            --                               NEXT_RUN_DATE =
            --                                   CALCULATE_NEXT_RUN_DATE1 (
            --                                       P_LAST_RUN_DATE    => SYSDATE,
            --                                       P_INTERVAL_VALUE   => I.INTERVAL_VALUE,
            --                                       P_BASE_UNIT        => I.BASE_UNIT,
            --                                       P_BY_MONTH         => I.BY_MONTH,
            --                                       P_BY_DAY           => I.BY_DAY,
            --                                       P_BY_HOUR          => I.BY_HOUR,
            --                                       P_BY_MINUTE        => I.BY_MINUTE)
            --                         WHERE OBJECT_ID = P_OBJECT_ID;
            --
            --                        COMMIT;
            --                    END IF;
            --END IF;
            END IF;
        --            END    IF;
        END LOOP;
    EXCEPTION
        WHEN OTHERS
        THEN
            UPDATE XXIP_DATA_SYNC_JOB_RUNS
               SET RUN_COMPLETION_DATE = SYSDATE,
                   LAST_UPDATE_DATE = SYSDATE,
                   RUN_STATUS = 'ERROR',
                   STATUS_MSG =
                          DBMS_UTILITY.FORMAT_ERROR_STACK
                       || ' - '
                       || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE
             WHERE RUN_ID = V_RUN_ID;

            COMMIT;
    END SYNC_DATA_OBJECT;

    PROCEDURE EXECUTE_CHUNK_JOB (P_OBJECT_ID   IN     NUMBER,
                                 P_JOB_ID      IN     NUMBER,
                                 P_RUN_ID      IN     NUMBER,
                                 P_FROM_REC    IN     NUMBER,
                                 P_TO_REC      IN     NUMBER,
                                 P_EXEC_TYPE   IN     VARCHAR2 DEFAULT NULL,
                                 O_STATUS         OUT VARCHAR2)
    IS
        CURSOR C_OBJECT_DETAILS IS
            SELECT A.OBJECT_ID,
                   A.OBJECT_NAME,
                   A.TABLE_NAME,
                   A.SYNC_QUERY,
                   A.MASTER_DATA_OBJECT_FLAG,
                   A.CREATED_BY,
                   B.JOB_ID,
                   B.JOB_NAME,
                   B.ENABLED_FLAG,
                   B.CREATION_DATE,
                   B.LAST_UPDATED_BY,
                   B.LAST_UPDATE_DATE,
                   B.LAST_RUN_DATE,
                   B.LAST_SUCCESS_RUN_DATE,
                   B.NEXT_RUN_DATE,
                   B.INTERVAL_VALUE,
                   B.BASE_UNIT,
                   B.BY_MONTH,
                   B.BY_DAY,
                   B.BY_HOUR,
                   B.BY_MINUTE,
                   B.DATA_CHUNKING,
                   BR.QUERY_STR,
                   BR.PARENT_RUN_ID,
                   R.COUNT_OF_REC
              FROM XXIP_DATA_SYNC_OBJECTS     A,
                   XXIP_DATA_SYNC_JOBS        B,
                   XXIP_DATA_SYNC_BATCH_RUNS  BR,
                   XXIP_DATA_SYNC_JOB_RUNS    R
             WHERE     A.OBJECT_ID = P_OBJECT_ID
                   AND A.OBJECT_ID = B.OBJECT_ID
                   AND B.JOB_ID = P_JOB_ID
                   AND BR.JOB_ID = B.JOB_ID
                   AND BR.RUN_ID = P_RUN_ID
                   AND R.RUN_ID = BR.PARENT_RUN_ID;

        CURSOR C_OBJECT_COLUMNS IS
              SELECT COLUMN_NAME,
                     DATA_TYPE,
                     COLUMN_SEQUENCE,
                     'COL' || LPAD (TO_CHAR (COLUMN_SEQUENCE), 3, '0')
                         RESULTS_COLUMN,
                     TIME_ZONE_FLAG
                FROM XXIP_DATA_SYNC_OBJECT_COLUMNS
               WHERE OBJECT_ID = P_OBJECT_ID
            ORDER BY COLUMN_SEQUENCE;

        V_RESULTS              CLOB;
        V_RESULTS_BLOB         BLOB;
        V_STATUS               VARCHAR2 (32000) := NULL;
        V_INSERT_STATEMENT     VARCHAR2 (32000) := NULL;
        V_TABLE_COLUMNS        VARCHAR2 (32000) := NULL;
        V_RESULTS_COLUMNS      VARCHAR2 (32000) := NULL;
        V_RUN_ID               NUMBER;

        V_RETRY_COUNT          NUMBER := 0;
        MAX_RETRIES   CONSTANT NUMBER := 5;
        V_QUERY                CLOB;
        V_LOADED_REC           NUMBER := 0;
    BEGIN
        FOR I IN C_OBJECT_DETAILS
        LOOP
            LOOP
                --                XXIP_DEBUG ('CHUKING ---3',
                --                                                '---------');

                BEGIN
                    DBMS_LOB.CREATETEMPORARY (V_RESULTS, TRUE);
                    DBMS_LOB.CREATETEMPORARY (LOB_LOC   => V_RESULTS_BLOB,
                                              CACHE     => TRUE,
                                              DUR       => DBMS_LOB.SESSION);

                    --V_QUERY := REPLACE (I.QUERY_STR, '''', '''''');

                    XXFDH_UTILITIES_DIRECT_PKG.RUN_QUERY (
                        P_QUERY     => I.QUERY_STR,
                        P_RESULTS   => V_RESULTS,
                        P_STATUS    => V_STATUS);

                    IF V_RESULTS IS NOT NULL
                    THEN
                        V_RESULTS_BLOB :=
                            APEX_UTIL.CLOB_TO_BLOB (P_CLOB      => V_RESULTS,
                                                    P_CHARSET   => 'AL32UTF8');


                        FOR J IN C_OBJECT_COLUMNS
                        LOOP
                            V_TABLE_COLUMNS :=
                                V_TABLE_COLUMNS || ', ' || J.COLUMN_NAME;
                            V_RESULTS_COLUMNS :=
                                   V_RESULTS_COLUMNS
                                || ', '
                                || CASE
                                       WHEN J.DATA_TYPE <> 'DATE'
                                       THEN
                                           J.RESULTS_COLUMN
                                       WHEN     J.DATA_TYPE = 'DATE'
                                            AND NVL (J.TIME_ZONE_FLAG, 'Y') =
                                                'Y'
                                       THEN
                                              'CASE WHEN '
                                           || J.RESULTS_COLUMN
                                           || ' IS NULL OR UPPER('
                                           || J.RESULTS_COLUMN
                                           || ') = ''NULL'' THEN NULL ELSE TO_DATE (TO_CHAR (TO_TIMESTAMP_TZ ('
                                           || J.RESULTS_COLUMN
                                           || ' , ''RRRR-MM-DD"T"HH24:MI:SS.FF3TZH:TZM'') , ''RRRR/MM/DD HH24:MI:SS'') , ''RRRR/MM/DD HH24:MI:SS'') END '
                                       ELSE
                                              'CASE WHEN '
                                           || J.RESULTS_COLUMN
                                           || ' IS NULL OR UPPER('
                                           || J.RESULTS_COLUMN
                                           || ') = ''NULL'' THEN NULL ELSE TO_DATE(SUBSTR('
                                           || J.RESULTS_COLUMN
                                           || ' , 1 , 10) , ''RRRR/MM/DD'') END '
                                   END;
                        END LOOP;

                        --                        XXIP_DEBUG ('CHUKING ---3 >> V_TABLE_COLUMNS ',
                        --                                                V_TABLE_COLUMNS);
                        --
                        --                                                XXIP_DEBUG ('CHUKING ---3 >> V_RESULTS_COLUMNS ',
                        --                                                V_RESULTS_COLUMNS);

                        V_TABLE_COLUMNS := SUBSTR (V_TABLE_COLUMNS, 3);
                        V_RESULTS_COLUMNS := SUBSTR (V_RESULTS_COLUMNS, 3);
                        V_INSERT_STATEMENT :=
                               'INSERT INTO '
                            || I.TABLE_NAME
                            || ' ('
                            || V_TABLE_COLUMNS
                            || ') SELECT '
                            || V_RESULTS_COLUMNS
                            || ' FROM TABLE (
                          APEX_DATA_PARSER.PARSE (
                             P_CONTENT     => :1,
                             P_FILE_TYPE   => 2)) WHERE LINE_NUMBER > 1';

                        --                        XXIP_DEBUG ('CHUKING ---3 >> V_INSERT_STATEMENT ',
                        --                                                V_INSERT_STATEMENT);

                        EXECUTE IMMEDIATE V_INSERT_STATEMENT
                            USING V_RESULTS_BLOB;

                        COMMIT;

                        DBMS_LOB.FREETEMPORARY (V_RESULTS_BLOB);
                        DBMS_LOB.FREETEMPORARY (V_RESULTS);

                        --                        IF P_EXEC_TYPE IS NULL                    -- NOT RETRY
                        --                        THEN
                        UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                           SET RUN_STATUS = 'SUCCESS',
                               STATUS_MSG = 'SUCCESS',
                               RUN_COMPLETION_DATE = SYSDATE,
                               LAST_UPDATE_DATE = SYSDATE
                         WHERE RUN_ID = P_RUN_ID;

                        COMMIT;

                        EXECUTE IMMEDIATE   'SELECT COUNT (1) FROM '
                                         || I.TABLE_NAME
                            INTO V_LOADED_REC;


                        UPDATE XXIP_DATA_SYNC_JOB_RUNS R
                           SET R.REC_LOADED = V_LOADED_REC,
                               R.LAST_UPDATE_DATE = SYSDATE
                         WHERE R.RUN_ID = I.PARENT_RUN_ID;

                        COMMIT;

                        IF I.COUNT_OF_REC = V_LOADED_REC
                        THEN
                            UPDATE XXIP_DATA_SYNC_JOB_RUNS R
                               SET R.RUN_STATUS = 'SUCCESS',
                                   R.STATUS_MSG = 'SUCCESS',
                                   R.LAST_UPDATE_DATE = SYSDATE,
                                   R.RUN_COMPLETION_DATE = SYSDATE
                             WHERE RUN_ID = I.PARENT_RUN_ID;

                            COMMIT;

                            UPDATE XXIP_DATA_SYNC_JOBS
                               SET LAST_UPDATE_DATE = SYSDATE,
                                   LAST_RUN_DATE = SYSDATE,
                                   LAST_SUCCESS_RUN_DATE = SYSDATE,
                                   NEXT_RUN_DATE =
                                       XXIP_DATA_SYNC_PKG.CALCULATE_NEXT_RUN_DATE (
                                           P_LAST_RUN_DATE   => SYSDATE,
                                           P_INTERVAL_VALUE   =>
                                               INTERVAL_VALUE,
                                           P_BASE_UNIT       => BASE_UNIT,
                                           P_BY_MONTH        => BY_MONTH,
                                           P_BY_DAY          => BY_DAY,
                                           P_BY_HOUR         => BY_HOUR,
                                           P_BY_MINUTE       => BY_MINUTE)
                             WHERE     OBJECT_ID = I.OBJECT_ID
                                   AND JOB_ID = I.JOB_ID;

                            COMMIT;
                        END IF;

                        --                            INSERT INTO XXIP_DATA_SYNC_BATCH_RUNS (
                        --                                            PARENT_RUN_ID,
                        --                                            JOB_ID,
                        --                                            OBJECT_ID,
                        --                                            QUERY_STR,
                        --                                            FROM_REC,
                        --                                            TO_REC,
                        --                                            RUN_STATUS,
                        --                                            STATUS_MSG,
                        --                                            RUN_START_DATE,
                        --                                            CREATION_DATE,
                        --                                            RUN_COMPLETION_DATE,
                        --                                            LAST_UPDATE_DATE)
                        --                                 VALUES (P_RUN_ID,
                        --                                         P_JOB_ID,
                        --                                         P_OBJECT_ID,
                        --                                         P_QUERY,
                        --                                         P_FROM_REC,
                        --                                         P_TO_REC,
                        --                                         'SUCCESS',
                        --                                         'SUCCESS',
                        --                                         SYSDATE,
                        --                                         SYSDATE,
                        --                                         SYSDATE,
                        --                                         SYSDATE)
                        --                              RETURNING RUN_ID
                        --                                   INTO V_RUN_ID;
                        --
                        --                            COMMIT;
                        --                        ELSE                                  --FOR RETRY ONLY
                        --                            UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                        --                               SET RUN_STATUS = 'SUCCESS',
                        --                                   STATUS_MSG = 'SUCCESS',
                        --                                   RUN_COMPLETION_DATE = SYSDATE,
                        --                                   LAST_UPDATE_DATE = SYSDATE
                        --                             WHERE RUN_ID = P_RUN_ID;
                        --
                        --                            COMMIT;
                        --                        END IF;

                        O_STATUS := 'Batch Successfully loaded';
                        EXIT;
                    ELSE
                        --                        IF P_EXEC_TYPE IS NULL
                        --                        THEN
                        UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                           SET RUN_STATUS = 'ERROR',
                               STATUS_MSG = 'NO RESULT FROM FUSION',
                               RUN_COMPLETION_DATE = SYSDATE,
                               LAST_UPDATE_DATE = SYSDATE
                         WHERE RUN_ID = P_RUN_ID;

                        COMMIT;

                        -- Log failure and retry
                        --                            INSERT INTO XXIP_DATA_SYNC_BATCH_RUNS (
                        --                                            PARENT_RUN_ID,
                        --                                            JOB_ID,
                        --                                            OBJECT_ID,
                        --                                            QUERY_STR,
                        --                                            FROM_REC,
                        --                                            TO_REC,
                        --                                            RUN_STATUS,
                        --                                            STATUS_MSG,
                        --                                            RUN_START_DATE,
                        --                                            CREATION_DATE)
                        --                                 VALUES (P_RUN_ID,
                        --                                         P_JOB_ID,
                        --                                         P_OBJECT_ID,
                        --                                         P_QUERY,
                        --                                         P_FROM_REC,
                        --                                         P_TO_REC,
                        --                                         'ERROR',
                        --                                         'NO RESULT FROM FUSION',
                        --                                         SYSDATE,
                        --                                         SYSDATE)
                        --                              RETURNING RUN_ID
                        --                                   INTO V_RUN_ID;
                        --
                        --                            COMMIT;
                        --                        END IF;

                        O_STATUS := 'NO RESULT FROM FUSION';

                        EXIT;
                    --                        V_RETRY_COUNT := V_RETRY_COUNT + 1;
                    --
                    --                        IF V_RETRY_COUNT >= MAX_RETRIES
                    --                        THEN
                    --                            UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                    --                               SET RUN_STATUS = 'ERROR',
                    --                                   STATUS_MSG =
                    --                                       'Max retries reached. Aborting.'
                    --                             WHERE RUN_ID = V_RUN_ID;
                    --
                    --                            COMMIT;
                    --
                    --                            O_STATUS := 'Max retries reached. Aborting.';
                    --                            EXIT;
                    --                        END IF;
                    --
                    --                        -- retry
                    --                        EXECUTE_CHUNK_JOB (P_QUERY       => P_QUERY,
                    --                                           P_OBJECT_ID   => P_OBJECT_ID,
                    --                                           P_JOB_ID      => P_JOB_ID,
                    --                                           P_RUN_ID      => V_RUN_ID,
                    --                                           P_FROM_REC    => P_FROM_REC,
                    --                                           P_TO_REC      => P_TO_REC,
                    --                                           O_STATUS      => V_STATUS);
                    --
                    --                        IF V_STATUS = 'Batch Successfully loaded'
                    --                        THEN
                    --                            -- Update child run status
                    --                            UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                    --                               SET RUN_STATUS = 'SUCCESS',
                    --                                   STATUS_MSG = 'SUCCESS'
                    --                             WHERE RUN_ID = V_RUN_ID;
                    --
                    --                            COMMIT;
                    --
                    --                            -- Update parent status recursively
                    --                            DECLARE
                    --                                V_CURRENT_RUN_ID   NUMBER := P_RUN_ID;
                    --                                V_PARENT_RUN_ID    NUMBER;
                    --                            BEGIN
                    --                                LOOP
                    --                                    SELECT PARENT_RUN_ID
                    --                                      INTO V_PARENT_RUN_ID
                    --                                      FROM XXIP_DATA_SYNC_BATCH_RUNS
                    --                                     WHERE RUN_ID = V_CURRENT_RUN_ID;
                    --
                    --                                    -- Update parent status if all children are successful
                    --                                    UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                    --                                       SET RUN_STATUS = 'SUCCESS',
                    --                                           STATUS_MSG =
                    --                                               'All child runs completed successfully'
                    --                                     WHERE     RUN_ID = V_PARENT_RUN_ID
                    --                                           AND NOT EXISTS
                    --                                                   (SELECT 1
                    --                                                      FROM XXIP_DATA_SYNC_BATCH_RUNS
                    --                                                     WHERE     PARENT_RUN_ID =
                    --                                                               V_PARENT_RUN_ID
                    --                                                           AND RUN_STATUS !=
                    --                                                               'SUCCESS');
                    --
                    --                                    COMMIT;
                    --                                    -- Exit if the current run is already the root (no parent)
                    --                                    EXIT WHEN V_CURRENT_RUN_ID =
                    --                                              V_PARENT_RUN_ID;
                    --
                    --                                    V_CURRENT_RUN_ID := V_PARENT_RUN_ID;
                    --                                END LOOP;
                    --                            END;


                    --                            -- Update parent status if all children are successful
                    --                            UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                    --                               SET RUN_STATUS = 'SUCCESS',
                    --                                   STATUS_MSG =
                    --                                       'All child runs completed successfully'
                    --                             WHERE     RUN_ID = P_RUN_ID
                    --                                   AND NOT EXISTS
                    --                                           (SELECT 1
                    --                                              FROM XXIP_DATA_SYNC_BATCH_RUNS
                    --                                             WHERE     PARENT_RUN_ID =
                    --                                                       P_RUN_ID
                    --                                                   AND RUN_STATUS !=
                    --                                                       'SUCCESS');
                    --
                    --                            COMMIT;
                    --                            EXIT;
                    --                        END IF;
                    END IF;
                EXCEPTION
                    WHEN OTHERS
                    THEN
                        O_STATUS :=
                               'Error ->>'
                            || DBMS_UTILITY.FORMAT_ERROR_STACK
                            || ' - '
                            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;

                        --                        IF P_EXEC_TYPE IS NULL
                        --                        THEN
                        --                            INSERT INTO XXIP_DATA_SYNC_BATCH_RUNS (
                        --                                            PARENT_RUN_ID,
                        --                                            JOB_ID,
                        --                                            OBJECT_ID,
                        --                                            QUERY_STR,
                        --                                            FROM_REC,
                        --                                            TO_REC,
                        --                                            RUN_STATUS,
                        --                                            STATUS_MSG,
                        --                                            RUN_START_DATE,
                        --                                            CREATION_DATE)
                        --                                 VALUES (
                        --                                            P_RUN_ID,
                        --                                            P_JOB_ID,
                        --                                            P_OBJECT_ID,
                        --                                            P_QUERY,
                        --                                            P_FROM_REC,
                        --                                            P_TO_REC,
                        --                                            'ERROR',
                        --                                               'Error ->>'
                        --                                            || DBMS_UTILITY.FORMAT_ERROR_STACK
                        --                                            || ' - '
                        --                                            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,
                        --                                            SYSDATE,
                        --                                            SYSDATE)
                        --                              RETURNING RUN_ID
                        --                                   INTO V_RUN_ID;
                        --
                        --                            COMMIT;
                        --                        ELSE
                        UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                           SET RUN_STATUS = 'ERROR',
                               STATUS_MSG =
                                      'Error ->>'
                                   || DBMS_UTILITY.FORMAT_ERROR_STACK
                                   || ' - '
                                   || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,
                               RUN_COMPLETION_DATE = SYSDATE,
                               LAST_UPDATE_DATE = SYSDATE
                         WHERE RUN_ID = P_RUN_ID;

                        COMMIT;
                        --                        END IF;

                        EXIT;
                END;
            END LOOP;
        END LOOP;
    END EXECUTE_CHUNK_JOB;


    PROCEDURE ADD_DATA_SYNC_JOB (P_OBJECT_ID         IN     NUMBER,
                                 P_INTERVAL_VALUE    IN     NUMBER,
                                 P_BASE_UNIT         IN     VARCHAR2,
                                 P_BY_MONTH          IN     NUMBER,
                                 P_BY_DAY            IN     NUMBER,
                                 P_BY_HOUR           IN     NUMBER,
                                 P_BY_MINUTE         IN     NUMBER,
                                 P_USER              IN     VARCHAR2,
                                 P_PRIM_COLUMNS      IN     VARCHAR2,
                                 P_DATA_CHUNKING     IN     VARCHAR2,
                                 P_FREQUENCY         IN     VARCHAR2,
                                 P_START_DATE        IN     DATE,
                                 P_CHUNK_SIZE        IN     NUMBER,
                                 P_CHUNKS_TO_RETRY   IN     NUMBER,
                                 O_STATUS               OUT VARCHAR2)
    IS
        V_JOB_COUNT   NUMBER := 0;
        V_STATUS      VARCHAR2 (32000) := NULL;
        V_JOB_ID      NUMBER;
    BEGIN
        BEGIN
            SELECT NVL (COUNT (*), 0) + 1
              INTO V_JOB_COUNT
              FROM XXIP_DATA_SYNC_JOBS
             WHERE P_OBJECT_ID = P_OBJECT_ID;
        EXCEPTION
            WHEN OTHERS
            THEN
                V_JOB_COUNT := 1;
        END;

        INSERT INTO XXIP_DATA_SYNC_JOBS (OBJECT_ID,
                                         JOB_NAME,
                                         ENABLED_FLAG,
                                         CREATED_BY,
                                         CREATION_DATE,
                                         LAST_UPDATED_BY,
                                         LAST_UPDATE_DATE,
                                         LAST_RUN_DATE,
                                         LAST_SUCCESS_RUN_DATE,
                                         NEXT_RUN_DATE,
                                         INTERVAL_VALUE,
                                         DATA_CHUNKING,
                                         BASE_UNIT,
                                         BY_MONTH,
                                         BY_DAY,
                                         BY_HOUR,
                                         BY_MINUTE,
                                         FREQUENCY,
                                         START_DATE,
                                         OBJECT_PRIM_COLUMN,
                                         CHUNK_SIZE,
                                         CHUNKS_TO_RETRY)
             VALUES (
                        P_OBJECT_ID,
                           'XXIP_DATA_SYNC_'
                        || P_OBJECT_ID
                        || '_'
                        || V_JOB_COUNT,
                        'Y',
                        P_USER,
                        SYSDATE,
                        P_USER,
                        SYSDATE,
                        NULL,
                        NULL,
                        CALCULATE_NEXT_RUN_DATE (
                            P_LAST_RUN_DATE    => NULL,
                            P_INTERVAL_VALUE   => P_INTERVAL_VALUE,
                            P_BASE_UNIT        => P_BASE_UNIT,
                            P_BY_MONTH         => P_BY_MONTH,
                            P_BY_DAY           => P_BY_DAY,
                            P_BY_HOUR          => P_BY_HOUR,
                            P_BY_MINUTE        => P_BY_MINUTE) --                     SYSDATE
                                                              ,
                        P_INTERVAL_VALUE,
                        P_DATA_CHUNKING,
                        P_BASE_UNIT,
                        P_BY_MONTH,
                        P_BY_DAY,
                        P_BY_HOUR,
                        P_BY_MINUTE,
                        P_FREQUENCY,
                        P_START_DATE,
                        P_PRIM_COLUMNS,
                        P_CHUNK_SIZE,
                        P_CHUNKS_TO_RETRY)
          RETURNING JOB_ID
               INTO V_JOB_ID;

        COMMIT;
        RUN_DATA_SYNC_JOB (V_JOB_ID, V_STATUS);
        V_STATUS := 'Success';
        O_STATUS := V_STATUS;
    END ADD_DATA_SYNC_JOB;

    PROCEDURE ENABLE_DATA_SYNC_JOB (P_JOB_ID   IN     NUMBER,
                                    P_USER     IN     VARCHAR2,
                                    P_FLAG     IN     VARCHAR2,
                                    P_CHUNK    IN     VARCHAR2,
                                    O_STATUS      OUT VARCHAR2)
    IS
        V_JOB_NAME   VARCHAR2 (1656);
        V_OLD_FLAG   VARCHAR2 (1656);
        V_FREQ       VARCHAR2 (1656);
    BEGIN
        SELECT ENABLED_FLAG
          INTO V_OLD_FLAG
          FROM XXIP_DATA_SYNC_JOBS
         WHERE JOB_ID = P_JOB_ID;

        SELECT NVL (FREQUENCY, 'ONE_TIME')
          INTO V_FREQ
          FROM XXIP_DATA_SYNC_JOBS
         WHERE JOB_ID = P_JOB_ID;

        IF P_FLAG <> V_OLD_FLAG AND 'ONE_TIME' <> V_FREQ
        THEN
            SELECT JOB_NAME
              INTO V_JOB_NAME
              FROM XXIP_DATA_SYNC_JOBS
             WHERE JOB_ID = P_JOB_ID;

            IF P_FLAG = 'Y'
            THEN
                DBMS_SCHEDULER.ENABLE (name => V_JOB_NAME);
            ELSE
                DBMS_SCHEDULER.DISABLE (name => V_JOB_NAME, FORCE => TRUE);
            END IF;
        END IF;

        UPDATE XXIP_DATA_SYNC_JOBS
           SET ENABLED_FLAG = P_FLAG, DATA_CHUNKING = P_CHUNK
         WHERE JOB_ID = P_JOB_ID;

        --COMMIT;
        IF SQL%ROWCOUNT = 0
        THEN
            O_STATUS := 'ERROR: No rows updated.';
        ELSE
            O_STATUS := 'SUCCESS: Record updated.';
        END IF;
    EXCEPTION
        WHEN OTHERS
        THEN
            O_STATUS := 'ERROR: ' || SQLERRM;
    END ENABLE_DATA_SYNC_JOB;

    PROCEDURE DISABLE_DATA_SYNC_JOB (P_JOB_ID   IN     NUMBER,
                                     P_USER     IN     VARCHAR2,
                                     O_STATUS      OUT VARCHAR2)
    IS
    BEGIN
        UPDATE XXIP_DATA_SYNC_JOBS
           SET ENABLED_FLAG = 'N'
         WHERE JOB_ID = P_JOB_ID;


        IF SQL%ROWCOUNT = 0
        THEN
            O_STATUS := 'ERROR: No rows updated.';
        ELSE
            O_STATUS := 'SUCCESS: Record updated.';
        END IF;
    EXCEPTION
        WHEN OTHERS
        THEN
            O_STATUS := 'ERROR: ' || SQLERRM;
    END DISABLE_DATA_SYNC_JOB;

    PROCEDURE RUN_DATA_SYNC_JOB (P_JOB_ID IN NUMBER, O_STATUS OUT VARCHAR2)
    IS
        V_FREQ     VARCHAR2 (200);
        V_STATUS   VARCHAR2 (32000) := NULL;

        CURSOR J_CUR IS
            SELECT JJ.JOB_ID,
                   JJ.OBJECT_ID,
                   JJ.JOB_NAME,
                   JJ.ENABLED_FLAG,
                   JJ.LAST_RUN_DATE,
                   JJ.LAST_SUCCESS_RUN_DATE,
                   JJ.NEXT_RUN_DATE,
                   JJ.INTERVAL_VALUE,
                   JJ.BASE_UNIT,
                   JJ.BY_MONTH,
                   JJ.BY_DAY,
                   JJ.BY_HOUR,
                   JJ.BY_MINUTE,
                   JJ.FREQUENCY
              FROM XXIP_DATA_SYNC_JOBS JJ
             WHERE JJ.ENABLED_FLAG = 'Y' AND JJ.JOB_ID = P_JOB_ID;
    BEGIN
        FOR J IN J_CUR
        LOOP
            V_FREQ := 'FREQ=';

            IF J.BASE_UNIT = 'YEAR'
            THEN
                V_FREQ := V_FREQ || 'YEARLY;';
            END IF;

            IF J.BASE_UNIT = 'MONTH'
            THEN
                V_FREQ := V_FREQ || 'MONTHLY;';
            END IF;

            IF J.BASE_UNIT = 'DAY'
            THEN
                V_FREQ := V_FREQ || 'DAILY;';
            END IF;

            IF J.BASE_UNIT = 'HOUR'
            THEN
                V_FREQ := V_FREQ || 'HOURLY;';
            END IF;

            IF J.BASE_UNIT = 'MINUTE'
            THEN
                V_FREQ := V_FREQ || 'MINUTELY;';
            END IF;

            IF J.INTERVAL_VALUE IS NOT NULL
            THEN
                V_FREQ := V_FREQ || 'INTERVAL=' || J.INTERVAL_VALUE || ';';
            END IF;

            IF J.BY_MONTH IS NOT NULL
            THEN
                V_FREQ := V_FREQ || 'BYMONTH=' || J.BY_MONTH || ';';
            END IF;

            IF J.BY_DAY IS NOT NULL AND J.BASE_UNIT != 'MONTH'
            THEN
                V_FREQ := V_FREQ || 'BYDAY=' || J.BY_DAY || ';';
            ELSIF J.BY_DAY IS NOT NULL AND J.BASE_UNIT = 'MONTH'
            THEN
                V_FREQ :=
                       V_FREQ
                    || 'BYDAY='
                    || CASE
                           WHEN J.BY_DAY = 1 THEN 'SUN'
                           WHEN J.BY_DAY = 2 THEN 'MON'
                           WHEN J.BY_DAY = 3 THEN 'TUE'
                           WHEN J.BY_DAY = 4 THEN 'WED'
                           WHEN J.BY_DAY = 5 THEN 'THU'
                           WHEN J.BY_DAY = 6 THEN 'FRI'
                           WHEN J.BY_DAY = 7 THEN 'SAT'
                           ELSE 'INVALID'
                       END
                    || ';';
            END IF;

            IF J.BY_HOUR IS NOT NULL
            THEN
                V_FREQ := V_FREQ || 'BYHOUR=' || J.BY_HOUR || ';';
            END IF;

            IF J.BY_MINUTE IS NOT NULL
            THEN
                V_FREQ := V_FREQ || 'BYMINUTE=' || J.BY_MINUTE || ';';
            END IF;

            DBMS_OUTPUT.PUT_LINE ('V_FREQ = ' || V_FREQ);

            IF J.FREQUENCY = 'SCHEDULE'
            THEN
                BEGIN
                    DBMS_SCHEDULER.CREATE_JOB (
                        job_name          => J.JOB_NAME,
                        job_class         => 'DEFAULT_JOB_CLASS',
                        job_type          => 'PLSQL_BLOCK',
                        start_date        => SYSDATE,
                        repeat_interval   => V_FREQ,
                        job_action        =>
                               'DECLARE S VARCHAR2(32000); BEGIN XXIP_DATA_SYNC_PKG.SYNC_DATA_OBJECT (P_OBJECT_ID =>'''
                            || J.OBJECT_ID
                            || ''', O_STATUS => S,'
                            || 'P_JOB_ID => '
                            || J.JOB_ID
                            || ' ); END;',
                        comments          => J.JOB_NAME,
                        AUTO_DROP         => FALSE,
                        ENABLED           => TRUE);
                END;
            ELSE
                BEGIN
                    DBMS_SCHEDULER.CREATE_JOB (
                        job_name     => J.JOB_NAME,
                        job_class    => 'DEFAULT_JOB_CLASS',
                        job_type     => 'PLSQL_BLOCK',
                        start_date   => SYSDATE,
                        --repeat_interval   => V_FREQ,
                        job_action   =>
                               'DECLARE S VARCHAR2(32000); BEGIN XXIP_DATA_SYNC_PKG.SYNC_DATA_OBJECT (P_OBJECT_ID =>'''
                            || J.OBJECT_ID
                            || ''', O_STATUS => S,'
                            || 'P_JOB_ID => '
                            || J.JOB_ID
                            || ' ); END;',
                        comments     => J.JOB_NAME,
                        AUTO_DROP    => FALSE,
                        ENABLED      => TRUE);
                END;
            END IF;
        END LOOP;

        V_STATUS := 'SUCCESS';
        O_STATUS := V_STATUS;
    END RUN_DATA_SYNC_JOB;

    FUNCTION CALCULATE_NEXT_RUN_DATE (
        P_LAST_RUN_DATE    IN DATE DEFAULT NULL,
        P_INTERVAL_VALUE   IN NUMBER,
        P_BASE_UNIT        IN VARCHAR2,
        P_BY_MONTH         IN NUMBER DEFAULT NULL,
        P_BY_DAY           IN NUMBER DEFAULT NULL,
        P_BY_HOUR          IN NUMBER DEFAULT NULL,
        P_BY_MINUTE        IN NUMBER DEFAULT NULL)
        RETURN DATE
    IS
        V_NEXT_RUN_DATE   DATE;
    BEGIN
        -- Default the last run date to SYSDATE if not provided
        --        IF P_LAST_RUN_DATE IS NULL
        --        THEN
        --            P_LAST_RUN_DATE := SYSDATE;
        --        END IF;

        -- Handle base unit logic
        CASE UPPER (P_BASE_UNIT)
            WHEN 'YEAR'
            THEN
                V_NEXT_RUN_DATE :=
                    ADD_MONTHS (NVL (P_LAST_RUN_DATE, SYSDATE),
                                P_INTERVAL_VALUE * 12);

                -- Adjust for specific month and day if provided
                IF P_BY_MONTH IS NOT NULL
                THEN
                    V_NEXT_RUN_DATE :=
                        ADD_MONTHS (TRUNC (V_NEXT_RUN_DATE, 'YEAR'),
                                    P_BY_MONTH - 1);
                END IF;

                IF P_BY_DAY IS NOT NULL
                THEN
                    V_NEXT_RUN_DATE :=
                        TRUNC (V_NEXT_RUN_DATE, 'MONTH') + (P_BY_DAY - 1);
                END IF;
            WHEN 'MONTH'
            THEN
                V_NEXT_RUN_DATE :=
                    ADD_MONTHS (NVL (P_LAST_RUN_DATE, SYSDATE),
                                P_INTERVAL_VALUE);

                -- Adjust for specific day if provided
                IF P_BY_DAY IS NOT NULL
                THEN
                    V_NEXT_RUN_DATE :=
                        TRUNC (V_NEXT_RUN_DATE, 'MONTH') + (P_BY_DAY - 1);


                    IF TO_CHAR (V_NEXT_RUN_DATE, 'MM') <>
                       TO_CHAR (ADD_MONTHS (V_NEXT_RUN_DATE, 0), 'MM')
                    THEN
                        RAISE_APPLICATION_ERROR (
                            -20001,
                            'Invalid P_BY_DAY: Exceeds days in the month.');
                    END IF;
                END IF;
            WHEN 'DAY'
            THEN
                V_NEXT_RUN_DATE :=
                    NVL (P_LAST_RUN_DATE, SYSDATE) + P_INTERVAL_VALUE;
            WHEN 'HOUR'
            THEN
                V_NEXT_RUN_DATE :=
                    NVL (P_LAST_RUN_DATE, SYSDATE) + (P_INTERVAL_VALUE / 24);
            WHEN 'MINUTE'
            THEN
                V_NEXT_RUN_DATE :=
                      NVL (P_LAST_RUN_DATE, SYSDATE)
                    + (P_INTERVAL_VALUE / 1440);
            ELSE
                V_NEXT_RUN_DATE := NULL;
        --                RAISE_APPLICATION_ERROR (
        --                    -20001,
        --                    'Invalid BASE_UNIT. Supported values: YEAR, MONTH, DAY, HOUR, MINUTE.');
        END CASE;

        -- Additional adjustments for time
        IF P_BY_HOUR IS NOT NULL
        THEN
            V_NEXT_RUN_DATE := TRUNC (V_NEXT_RUN_DATE) + (P_BY_HOUR / 24);
        END IF;

        IF P_BY_MINUTE IS NOT NULL
        THEN
            V_NEXT_RUN_DATE := V_NEXT_RUN_DATE + (P_BY_MINUTE / 1440);
        END IF;

        RETURN V_NEXT_RUN_DATE;
    EXCEPTION
        WHEN OTHERS
        THEN
            V_NEXT_RUN_DATE := NULL;
    --            RAISE_APPLICATION_ERROR (
    --                -20002,
    --                'Error calculating next run date: ' || SQLERRM);
    END CALCULATE_NEXT_RUN_DATE;

    PROCEDURE RETEY_FAILED_RUNS (P_OBJECT_ID   IN NUMBER,
                                 P_JOB_ID      IN NUMBER,
                                 P_RUN_ID      IN NUMBER)
    IS
        CURSOR C_MAIN_RUNS IS
            SELECT R.RUN_ID,
                   R.COUNT_OF_REC,
                   O.TABLE_NAME,
                   R.JOB_ID,
                   R.OBJECT_ID
              FROM XXIP_DATA_SYNC_JOB_RUNS R, XXIP_DATA_SYNC_OBJECTS O
             WHERE     R.OBJECT_ID = O.OBJECT_ID
                   AND R.RUN_STATUS = 'ERROR'
                   AND R.STATUS_MSG = 'PARTIALLY LOADED .. RETRYING'
                   AND R.OBJECT_ID = P_OBJECT_ID
                   AND R.JOB_ID = P_JOB_ID
                   AND R.RUN_ID = P_RUN_ID;

        CURSOR C_RUN_GROUPS IS
              SELECT COUNT (BR.RUN_ID)     ERROR_COUNT,
                     R.OBJECT_ID,
                     R.JOB_ID,
                     R.RUN_ID
                FROM XXIP_DATA_SYNC_BATCH_RUNS BR,
                     XXIP_DATA_SYNC_JOB_RUNS  R,
                     XXIP_DATA_SYNC_OBJECTS   O
               WHERE     R.OBJECT_ID = O.OBJECT_ID
                     AND BR.PARENT_RUN_ID = R.RUN_ID
                     AND BR.JOB_ID = R.JOB_ID
                     AND BR.RUN_STATUS = 'ERROR'
                     AND O.OBJECT_ID = P_OBJECT_ID
                     AND R.JOB_ID = P_JOB_ID
                     AND R.RUN_ID = P_RUN_ID
            GROUP BY R.OBJECT_ID, R.JOB_ID, R.RUN_ID;


        CURSOR C_F_RUNS (P_G_RUN_ID IN NUMBER)
        IS
              SELECT BR.RUN_ID,
                     BR.PARENT_RUN_ID,
                     BR.QUERY_STR,
                     BR.OBJECT_ID,
                     BR.JOB_ID,
                     BR.FROM_REC,
                     BR.TO_REC,
                     R.COUNT_OF_REC,
                     O.TABLE_NAME,
                     JJ.JOB_NAME,
                     JJ.ENABLED_FLAG,
                     JJ.CREATION_DATE,
                     JJ.LAST_UPDATED_BY,
                     JJ.LAST_UPDATE_DATE,
                     JJ.LAST_RUN_DATE,
                     JJ.LAST_SUCCESS_RUN_DATE,
                     JJ.NEXT_RUN_DATE,
                     JJ.INTERVAL_VALUE,
                     JJ.BASE_UNIT,
                     JJ.BY_MONTH,
                     JJ.BY_DAY,
                     JJ.BY_HOUR,
                     JJ.BY_MINUTE,
                     JJ.DATA_CHUNKING,
                     JJ.OBJECT_PRIM_COLUMN,
                     JJ.CHUNK_SIZE,
                     JJ.CHUNKS_TO_RETRY
                FROM XXIP_DATA_SYNC_BATCH_RUNS BR,
                     XXIP_DATA_SYNC_JOB_RUNS  R,
                     XXIP_DATA_SYNC_OBJECTS   O,
                     XXIP_DATA_SYNC_JOBS      JJ
               WHERE     R.OBJECT_ID = O.OBJECT_ID
                     AND BR.PARENT_RUN_ID = R.RUN_ID
                     AND JJ.JOB_ID = R.JOB_ID
                     AND JJ.JOB_ID = BR.JOB_ID
                     AND BR.RUN_STATUS = 'ERROR' --AND BR.STATUS_MSG = 'NO RESULT FROM FUSION'
                     --AND ROWNUM <= P_ROW_NUM
                     AND JJ.JOB_ID = P_JOB_ID
                     AND O.OBJECT_ID = P_OBJECT_ID
                     AND JJ.JOB_ID = P_JOB_ID
                     AND R.RUN_ID = P_G_RUN_ID
            ORDER BY BR.PARENT_RUN_ID;



        V_STATUS            VARCHAR2 (32767);
        V_FINAL_ROW_COUNT   NUMBER := 0;
        V_SEQ               NUMBER := 0;
        V_RETRY_JOB_COUNT   NUMBER := 0;
        V_ERROR_COUNT       NUMBER := 0;
        V_LOOP_COUNTER      NUMBER := 0;
        V_QUERY             CLOB;
    BEGIN
--        FOR R IN C_MAIN_RUNS
--        LOOP
--            EXECUTE IMMEDIATE 'SELECT COUNT (1) FROM ' || R.TABLE_NAME
--                INTO V_FINAL_ROW_COUNT;
--
--            IF V_FINAL_ROW_COUNT = R.COUNT_OF_REC
--            THEN
--                UPDATE XXIP_DATA_SYNC_JOB_RUNS T
--                   SET T.RUN_STATUS = 'SUCCESS',
--                       T.STATUS_MSG = 'SUCCESS',
--                       T.LAST_UPDATE_DATE = SYSDATE,
--                       T.RUN_COMPLETION_DATE = SYSDATE
--                 WHERE T.RUN_ID = R.RUN_ID;
--
--                COMMIT;
--
--                UPDATE APPS.XXIP_DATA_SYNC_JOBS
--                   SET LAST_UPDATE_DATE = SYSDATE,
--                       LAST_RUN_DATE = SYSDATE,
--                       LAST_SUCCESS_RUN_DATE = SYSDATE,
--                       NEXT_RUN_DATE =
--                           CALCULATE_NEXT_RUN_DATE (
--                               P_LAST_RUN_DATE    => SYSDATE,
--                               P_INTERVAL_VALUE   => INTERVAL_VALUE,
--                               P_BASE_UNIT        => BASE_UNIT,
--                               P_BY_MONTH         => BY_MONTH,
--                               P_BY_DAY           => BY_DAY,
--                               P_BY_HOUR          => BY_HOUR,
--                               P_BY_MINUTE        => BY_MINUTE)
--                 WHERE OBJECT_ID = R.OBJECT_ID AND JOB_ID = R.JOB_ID;
--
--                COMMIT;
--            END IF;
--        END LOOP;

        FOR G IN C_RUN_GROUPS
        LOOP
            V_SEQ := 0;

            FOR I IN C_F_RUNS (G.RUN_ID)
            LOOP
                --            SELECT COUNT (1)
                --              INTO V_RETRY_JOB_COUNT
                --              FROM DBA_SCHEDULER_JOBS
                --             WHERE UPPER (JOB_NAME) LIKE '%' || I.JOB_NAME || '%_R%';

                --            IF V_RETRY_JOB_COUNT = 0
                --            THEN
                --DBMS_SESSION.SLEEP (1);

                ---------- OLD
                --                DECLARE
                --                    S   VARCHAR2 (32000);
                --                BEGIN
                --                    XXIP_DATA_SYNC_PKG1.EXECUTE_CHUNK_JOB (
                --                        P_OBJECT_ID   => I.OBJECT_ID,
                --                        P_QUERY       => I.QUERY_STR,
                --                        P_RUN_ID      => I.RUN_ID,
                --                        P_FROM_REC    => I.FROM_REC,
                --                        P_TO_REC      => I.TO_REC,
                --                        P_EXEC_TYPE   => 'RETRY',
                --                        O_STATUS      => S,
                --                        P_JOB_ID      => I.JOB_ID);
                --                END;
                ---------

                --V_QUERY := REPLACE (I.QUERY_STR, '''', '''''');

                V_LOOP_COUNTER := V_LOOP_COUNTER + 1;
                -- retry
                V_SEQ := V_SEQ + 1;         --XXIP_SYNC_TMP_COUNT_SEQ.NEXTVAL;
                DBMS_SCHEDULER.CREATE_JOB (
                    JOB_NAME     => I.JOB_NAME || '_DR' || TO_CHAR (V_SEQ),
                    JOB_CLASS    => 'DEFAULT_JOB_CLASS',
                    JOB_TYPE     => 'PLSQL_BLOCK',
                    START_DATE   => SYSDATE,
                    --repeat_interval   => V_FREQ,
                    JOB_ACTION   =>
                           'DECLARE S VARCHAR2(32000); BEGIN XXIP_DATA_SYNC_PKG.EXECUTE_CHUNK_JOB (P_OBJECT_ID =>'''
                        || I.OBJECT_ID
                        || ''', P_RUN_ID =>'''
                        || I.RUN_ID
                        || ''' , P_FROM_REC =>'''
                        || I.FROM_REC
                        || ''' , P_TO_REC =>'''
                        || I.TO_REC
                        || ''' , P_EXEC_TYPE =>''RETRY'' , O_STATUS => S'
                        || ' , P_JOB_ID => '
                        || I.JOB_ID
                        || ' ); END;',
                    COMMENTS     => I.JOB_NAME || '_DR' || TO_CHAR (V_SEQ),
                    AUTO_DROP    => TRUE,
                    ENABLED      => TRUE);

                IF     V_SEQ = I.CHUNKS_TO_RETRY
                   AND (G.ERROR_COUNT - V_LOOP_COUNTER >= I.CHUNKS_TO_RETRY)
                THEN
                    V_SEQ := 0;

                    LOOP
                        SELECT COUNT (1)
                          INTO V_RETRY_JOB_COUNT
                          FROM DBA_SCHEDULER_JOBS
                         WHERE UPPER (JOB_NAME) LIKE
                                   '%' || I.JOB_NAME || '%_DR%';

                        IF V_RETRY_JOB_COUNT = 0
                        THEN
                            EXIT;
                        END IF;
                    END LOOP;
                END IF;

                --            END IF;

                --            EXECUTE_CHUNK_JOB (P_QUERY       => I.QUERY_STR,
                --                               P_OBJECT_ID   => I.OBJECT_ID,
                --                               P_JOB_ID      => I.JOB_ID,
                --                               P_RUN_ID      => I.RUN_ID,
                --                               P_FROM_REC    => I.FROM_REC,
                --                               P_TO_REC      => I.TO_REC,
                --                               O_STATUS      => V_STATUS);

                --            IF V_STATUS = 'Batch Successfully loaded'
                --            THEN
                --                UPDATE XXIP_DATA_SYNC_BATCH_RUNS
                --                   SET RUN_STATUS = 'SUCCESS', STATUS_MSG = 'SUCCESS'
                --                 WHERE RUN_ID = I.RUN_ID;
                --
                --                COMMIT;
                --            END IF;

                EXECUTE IMMEDIATE 'SELECT COUNT (1) FROM ' || I.TABLE_NAME
                    INTO V_FINAL_ROW_COUNT;

                IF V_FINAL_ROW_COUNT = I.COUNT_OF_REC
                THEN
                    UPDATE XXIP_DATA_SYNC_JOB_RUNS T
                       SET T.RUN_STATUS = 'SUCCESS',
                           T.STATUS_MSG = 'SUCCESS',
                           T.LAST_UPDATE_DATE = SYSDATE,
                           T.RUN_COMPLETION_DATE = SYSDATE
                     WHERE T.RUN_ID = I.PARENT_RUN_ID;

                    COMMIT;

                    UPDATE XXIP_DATA_SYNC_JOBS
                       SET LAST_UPDATE_DATE = SYSDATE,
                           LAST_RUN_DATE = SYSDATE,
                           LAST_SUCCESS_RUN_DATE = SYSDATE,
                           NEXT_RUN_DATE =
                               CALCULATE_NEXT_RUN_DATE (
                                   P_LAST_RUN_DATE    => SYSDATE,
                                   P_INTERVAL_VALUE   => I.INTERVAL_VALUE,
                                   P_BASE_UNIT        => I.BASE_UNIT,
                                   P_BY_MONTH         => I.BY_MONTH,
                                   P_BY_DAY           => I.BY_DAY,
                                   P_BY_HOUR          => I.BY_HOUR,
                                   P_BY_MINUTE        => I.BY_MINUTE)
                     WHERE OBJECT_ID = I.OBJECT_ID AND JOB_ID = I.JOB_ID;

                    COMMIT;
                END IF;
            --            UPDATE XXIP_DATA_SYNC_JOB_RUNS R
            --               SET R.RUN_STATUS = 'SUCCESS',
            --                   R.STATUS_MSG = 'SUCCESS',
            --                   R.LAST_UPDATE_DATE = SYSDATE,
            --                   R.RUN_COMPLETION_DATE = SYSDATE
            --             WHERE     R.RUN_ID = I.PARENT_RUN_ID
            --                   AND R.RUN_STATUS = 'RUNNING'
            --                   AND R.STATUS_MSG = 'RUNNING'
            --                   AND R.RUN_ID IN
            --                           (  SELECT B.PARENT_RUN_ID
            --                                FROM XXIP_DATA_SYNC_BATCH_RUNS B
            --                            GROUP BY B.PARENT_RUN_ID
            --                              HAVING COUNT (B.PARENT_RUN_ID) =
            --                                     (SELECT COUNT (B1.PARENT_RUN_ID)
            --                                        FROM XXIP_DATA_SYNC_BATCH_RUNS B1
            --                                       WHERE     B1.PARENT_RUN_ID =
            --                                                 I.PARENT_RUN_ID
            --                                             AND NVL (B1.RUN_STATUS, 'X') =
            --                                                 'SUCCESS'));

            --            COMMIT;
            END LOOP;
        END LOOP;
    END RETEY_FAILED_RUNS;
END XXIP_DATA_SYNC_PKG;
/
