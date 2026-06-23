CREATE OR REPLACE PACKAGE APPS.XXIP_PROCESSES_PKG
AS
   PROCEDURE CREATE_PROCESS (P_SOURCE_ID      IN     NUMBER,
                             P_PROCESS_NAME   IN     VARCHAR2,
                             P_USER           IN     VARCHAR2,
                             P_PROCESS_ID        OUT NUMBER,
                             P_STATUS            OUT VARCHAR2);

   PROCEDURE RENAME_PROCESS (P_PROCESS_ID     IN     NUMBER,
                             P_PROCESS_NAME   IN     VARCHAR2,
                             P_USER           IN     VARCHAR2,
                             P_STATUS            OUT VARCHAR2);

   PROCEDURE VALIDATE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                               P_USER         IN     VARCHAR2,
                               P_STATUS          OUT VARCHAR2);

   PROCEDURE ENABLE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                             P_USER         IN     VARCHAR2,
                             P_STATUS          OUT VARCHAR2);

   PROCEDURE DISABLE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                              P_USER         IN     VARCHAR2,
                              P_STATUS          OUT VARCHAR2);

   PROCEDURE DELETE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                             P_USER         IN     VARCHAR2,
                             P_STATUS          OUT VARCHAR2);

   PROCEDURE COLLECT_PROCESS_DEPENDENCIES (P_PROCESS_ID   IN     NUMBER,
                                           P_USER         IN     VARCHAR2,
                                           P_STATUS          OUT VARCHAR2);

   PROCEDURE PREPARE_DEPLOYMENT_SCRIPTS (P_PROCESS_ID   IN     NUMBER,
                                         P_USER         IN     VARCHAR2,
                                         P_STATUS          OUT VARCHAR2);

   PROCEDURE IMPORT_PROCESS_DEFINITION (
                                        P_FILE_CONTENT   IN     BLOB,
                                        P_STATUS            OUT VARCHAR2);
END XXIP_PROCESSES_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXIP_PROCESSES_PKG
AS
   PROCEDURE CREATE_PROCESS (P_SOURCE_ID      IN     NUMBER,
                             P_PROCESS_NAME   IN     VARCHAR2,
                             P_USER           IN     VARCHAR2,
                             P_PROCESS_ID        OUT NUMBER,
                             P_STATUS            OUT VARCHAR2)
   IS
      V_PROCESS_ID       NUMBER := 0;
      L_PROCESS_EXISTS   NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO L_PROCESS_EXISTS
           FROM XXIP_SOURCE_PROCESSES
          WHERE     1 = 1
                AND REGEXP_REPLACE (
                       REGEXP_REPLACE (LOWER (PROCESS_NAME), '[0-9]', ''),
                       ' {1,}',
                       '') =
                       REGEXP_REPLACE (
                          REGEXP_REPLACE (LOWER (P_PROCESS_NAME),
                                          '[0-9]',
                                          ''),
                          ' {1,}',
                          '');
      END;

      IF L_PROCESS_EXISTS > 0
      THEN
         P_STATUS := 'Process name is already exists!';
      ELSE
         INSERT INTO XXIP_SOURCE_PROCESSES (SOURCE_ID,
                                            PROCESS_NAME,
                                            ENABLED_FLAG,
                                            VALIDATED_DATE,
                                            VALIDATION_STATUS,
                                            ERROR_MESSAGES,
                                            CREATED_BY,
                                            CREATION_DATE,
                                            LAST_UPDATED_BY,
                                            LAST_UPDATE_DATE)
              VALUES (P_SOURCE_ID,
                      P_PROCESS_NAME,
                      'N',
                      NULL,
                      NULL,
                      NULL,
                      P_USER,
                      SYSDATE,
                      P_USER,
                      SYSDATE)
           RETURNING PROCESS_ID
                INTO V_PROCESS_ID;

         COMMIT;
         P_PROCESS_ID := V_PROCESS_ID;
         P_STATUS := 'SUCCESS';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END CREATE_PROCESS;

   PROCEDURE RENAME_PROCESS (P_PROCESS_ID     IN     NUMBER,
                             P_PROCESS_NAME   IN     VARCHAR2,
                             P_USER           IN     VARCHAR2,
                             P_STATUS            OUT VARCHAR2)
   IS
      L_PROCESS_EXISTS   NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO L_PROCESS_EXISTS
           FROM XXIP_SOURCE_PROCESSES
          WHERE     1 = 1
                AND REGEXP_REPLACE (
                       REGEXP_REPLACE (LOWER (PROCESS_NAME), '[0-9]', ''),
                       ' {1,}',
                       '') =
                       REGEXP_REPLACE (
                          REGEXP_REPLACE (LOWER (P_PROCESS_NAME),
                                          '[0-9]',
                                          ''),
                          ' {1,}',
                          '');
      END;

      IF L_PROCESS_EXISTS > 0
      THEN
         P_STATUS := 'Process name is already exists!';
      ELSE
         UPDATE XXIP_SOURCE_PROCESSES
            SET PROCESS_NAME = P_PROCESS_NAME,
                LAST_UPDATED_BY = P_USER,
                LAST_UPDATE_DATE = SYSDATE
          WHERE PROCESS_ID = P_PROCESS_ID;

         COMMIT;
         P_STATUS := 'SUCCESS';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END RENAME_PROCESS;

   PROCEDURE VALIDATE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                               P_USER         IN     VARCHAR2,
                               P_STATUS          OUT VARCHAR2)
   IS
      CURSOR C_PROCESS_FLOWS
      IS
         SELECT PF.FLOW_ID
           FROM XXIP_PROCESS_FLOWS PF
          WHERE PF.PROCESS_ID = P_PROCESS_ID AND ENABLED_FLAG = 'Y';

      CURSOR C_FLOW_STATA
      IS
         SELECT PF.VALIDATION_STATUS, PF.ERROR_MESSAGES, PF.FLOW_NAME
           FROM XXIP_PROCESS_FLOWS PF
          WHERE PF.PROCESS_ID = P_PROCESS_ID AND ENABLED_FLAG = 'Y';

      V_FLOW_VALIDATION_STATUS   VARCHAR2 (32000) := NULL;
      V_VALIDATION_STATUS        VARCHAR2 (32000) := 'SUCCESS';
      V_VALIDATION_MESSAGE       VARCHAR2 (32000) := 'OK';
   BEGIN
      FOR I IN C_PROCESS_FLOWS
      LOOP
         XXIP_FLOWS_PKG.VALIDATE_PROCESS_FLOW (
            P_FLOW_ID   => I.FLOW_ID,
            P_USER      => P_USER,
            P_STATUS    => V_FLOW_VALIDATION_STATUS);
      END LOOP;

      FOR J IN C_FLOW_STATA
      LOOP
         IF J.VALIDATION_STATUS <> 'SUCCESS'
         THEN
            V_VALIDATION_STATUS := 'ERROR';
            V_VALIDATION_MESSAGE :=
                  V_VALIDATION_MESSAGE
               || J.FLOW_NAME
               || ': '
               || J.ERROR_MESSAGES
               || ' , ';
         END IF;
      END LOOP;

      UPDATE XXIP_SOURCE_PROCESSES
         SET VALIDATED_DATE = SYSDATE,
             VALIDATION_STATUS = V_VALIDATION_STATUS,
             ERROR_MESSAGES = V_VALIDATION_MESSAGE,
             LAST_UPDATED_BY = P_USER,
             LAST_UPDATE_DATE = SYSDATE
       WHERE PROCESS_ID = P_PROCESS_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END VALIDATE_PROCESS;

   PROCEDURE ENABLE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                             P_USER         IN     VARCHAR2,
                             P_STATUS          OUT VARCHAR2)
   IS
      V_PROCESS_FLOW_COUNT   NUMBER := 0;
      V_VALIDATION_STATUS    VARCHAR2 (32000) := NULL;
      V_STATUS               VARCHAR2 (32000) := NULL;
      L_PROCESS_STATUS_CHK   NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO V_PROCESS_FLOW_COUNT
           FROM XXIP_PROCESS_FLOWS PF, XXIP_PROCESS_FLOW_STEPS PFS
          WHERE PF.PROCESS_ID = P_PROCESS_ID AND PF.FLOW_ID = PFS.FLOW_ID;
      EXCEPTION
         WHEN OTHERS
         THEN
            V_PROCESS_FLOW_COUNT := 0;
      END;

      IF V_PROCESS_FLOW_COUNT > 0
      THEN
         VALIDATE_PROCESS (P_PROCESS_ID   => P_PROCESS_ID,
                           P_USER         => P_USER,
                           P_STATUS       => V_VALIDATION_STATUS);

         BEGIN
            SELECT SP.VALIDATION_STATUS
              INTO V_VALIDATION_STATUS
              FROM XXIP_SOURCE_PROCESSES SP
             WHERE SP.PROCESS_ID = P_PROCESS_ID;
         EXCEPTION
            WHEN OTHERS
            THEN
               V_VALIDATION_STATUS := 'ERROR';
         END;

         IF V_VALIDATION_STATUS = 'SUCCESS'
         THEN
            V_STATUS := 'SUCCESS';
         ELSIF V_VALIDATION_STATUS = 'ERROR '
         THEN
            V_STATUS :=
               'This process has validation errors and cannot be enabled';
         END IF;
      ELSIF V_PROCESS_FLOW_COUNT <= 0
      THEN
         V_STATUS := 'This process has no flows defined';
      END IF;


      BEGIN
         SELECT COUNT (*)
           INTO L_PROCESS_STATUS_CHK
           FROM XXIP_SOURCE_PROCESSES
          WHERE 1 = 1 AND PROCESS_ID = P_PROCESS_ID AND ENABLED_FLAG = 'Y';
      END;

      IF L_PROCESS_STATUS_CHK > 0
      THEN
         P_STATUS := 'Process is already Enabled!';
      ELSE
         UPDATE XXIP_SOURCE_PROCESSES SP
            SET ENABLED_FLAG = DECODE (V_STATUS, 'SUCCESS', 'Y', 'N'),
                LAST_UPDATED_BY = P_USER,
                LAST_UPDATE_DATE = SYSDATE
          WHERE SP.PROCESS_ID = P_PROCESS_ID;

         COMMIT;
         P_STATUS := 'SUCCESS';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END ENABLE_PROCESS;


   PROCEDURE DISABLE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                              P_USER         IN     VARCHAR2,
                              P_STATUS          OUT VARCHAR2)
   IS
      L_PROCESS_STATUS_CHK   VARCHAR2 (1);
   BEGIN
      BEGIN
         SELECT 'Y'                    -- Check if Process is already disabled
           INTO L_PROCESS_STATUS_CHK
           FROM XXIP_SOURCE_PROCESSES
          WHERE 1 = 1 AND PROCESS_ID = P_PROCESS_ID AND ENABLED_FLAG = 'N';
      EXCEPTION
         WHEN OTHERS
         THEN
            L_PROCESS_STATUS_CHK := 'N';
      END;

      DBMS_OUTPUT.PUT_LINE (
         'L_PROCESS_STATUS_CHK = ' || L_PROCESS_STATUS_CHK);

      IF L_PROCESS_STATUS_CHK = 'N'
      THEN
         BEGIN
            SELECT 'Y'           --Check if Process is used in running process
              INTO L_PROCESS_STATUS_CHK
              FROM XXIP_PROCESS_RUNS XPR
             WHERE 1 = 1 AND XPR.PROCESS_ID = P_PROCESS_ID;
         EXCEPTION
            WHEN TOO_MANY_ROWS
            THEN
               L_PROCESS_STATUS_CHK := 'Y';
            WHEN OTHERS
            THEN
               L_PROCESS_STATUS_CHK := 'N';
         END;

         DBMS_OUTPUT.PUT_LINE (
            'L_PROCESS_STATUS_CHK = ' || L_PROCESS_STATUS_CHK);

         IF L_PROCESS_STATUS_CHK = 'N'
         THEN
            BEGIN
               SELECT 'Y'        --Check if Process is used in running process
                 INTO L_PROCESS_STATUS_CHK
                 FROM XXIP_PROCESS_FLOWS XPF
                WHERE     1 = 1
                      AND XPF.PROCESS_ID = P_PROCESS_ID
                      AND ENABLED_FLAG = 'Y';
            EXCEPTION
               WHEN TOO_MANY_ROWS
               THEN
                  L_PROCESS_STATUS_CHK := 'Y';
               WHEN OTHERS
               THEN
                  L_PROCESS_STATUS_CHK := 'N';
            END;

            DBMS_OUTPUT.PUT_LINE (
               'L_PROCESS_STATUS_CHK = ' || L_PROCESS_STATUS_CHK);

            IF L_PROCESS_STATUS_CHK = 'N'
            THEN
               UPDATE XXIP_SOURCE_PROCESSES SP
                  SET ENABLED_FLAG = 'N',
                      LAST_UPDATED_BY = P_USER,
                      LAST_UPDATE_DATE = SYSDATE
                WHERE SP.PROCESS_ID = P_PROCESS_ID;

               COMMIT;
               P_STATUS := 'SUCCESS';
               DBMS_OUTPUT.PUT_LINE ('P_STATUS = ' || P_STATUS);
            ELSIF L_PROCESS_STATUS_CHK <> 'N'
            THEN
               P_STATUS :=
                  'This process contains enabled flows and cannot be disabled';
            END IF;
         ELSIF L_PROCESS_STATUS_CHK <> 'N'
         THEN
            P_STATUS := 'A process is curently running and cannot be disabled';
         END IF;
      ELSIF L_PROCESS_STATUS_CHK <> 'N'
      THEN
         P_STATUS := 'Process is already disabled';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END DISABLE_PROCESS;

   PROCEDURE DELETE_PROCESS (P_PROCESS_ID   IN     NUMBER,
                             P_USER         IN     VARCHAR2,
                             P_STATUS          OUT VARCHAR2)
   IS
      L_PROCESS_STATUS_CHK   VARCHAR2 (1);
      L_PROCESS_REFERENCES   NUMBER;
   BEGIN
      BEGIN
         SELECT SUM (CNT)
           INTO L_PROCESS_REFERENCES
           FROM (SELECT NVL (COUNT (RULE_ID), 0) CNT
                   FROM XXIP_PROCESS_MAPPING_RULES
                  WHERE PROCESS_ID = P_PROCESS_ID
                 UNION ALL
                 SELECT NVL (COUNT (RULE_ID), 0) CNT
                   FROM XXIP_PROCESS_AGGREGATION_RULES
                  WHERE PROCESS_ID = P_PROCESS_ID
                 UNION ALL
                 SELECT NVL (COUNT (RULE_ID), 0) CNT
                   FROM XXIP_PROCESS_INTERFACING_RULES
                  WHERE PROCESS_ID = P_PROCESS_ID
                 UNION ALL
                 SELECT NVL (COUNT (RULE_ID), 0) CNT
                   FROM XXIP_PROCESS_VALIDATION_RULES
                  WHERE PROCESS_ID = P_PROCESS_ID);
      EXCEPTION
         WHEN OTHERS
         THEN
            L_PROCESS_REFERENCES := 1;
      END;

      IF L_PROCESS_REFERENCES = 0
      THEN
         BEGIN
            SELECT 'Y'              --Check if Process is used in process flow
              INTO L_PROCESS_STATUS_CHK
              FROM XXIP_PROCESS_FLOWS XPF
             WHERE 1 = 1 AND XPF.PROCESS_ID = P_PROCESS_ID;
         EXCEPTION
            WHEN OTHERS
            THEN
               L_PROCESS_STATUS_CHK := 'N';
         END;

         IF L_PROCESS_STATUS_CHK = 'N'
         THEN
            /*check if this process has any run history*/
            BEGIN
               SELECT 'Y'        --Check if Process is used in running process
                 INTO L_PROCESS_STATUS_CHK
                 FROM XXIP_PROCESS_RUNS XPR
                WHERE 1 = 1 AND XPR.PROCESS_ID = P_PROCESS_ID --AND XPR.RUN_MODE = '' -- To be added
                                                             --AND XPR.RUN_STATUS = ''
               ;
            EXCEPTION
               WHEN OTHERS
               THEN
                  L_PROCESS_STATUS_CHK := 'N';
            END;

            IF L_PROCESS_STATUS_CHK = 'N'
            THEN
               DELETE FROM XXIP_SOURCE_PROCESSES SP
                     WHERE SP.PROCESS_ID = P_PROCESS_ID;

               COMMIT;
               P_STATUS := 'SUCCESS';
            ELSIF L_PROCESS_STATUS_CHK <> 'N'
            THEN
               P_STATUS := 'A process is in running status, Cannot delete!';
            END IF;
         ELSIF L_PROCESS_STATUS_CHK <> 'N'
         THEN
            P_STATUS := 'Cannot delete, Process flow is exists!';
         END IF;
      ELSIF L_PROCESS_REFERENCES <> 0
      THEN
         P_STATUS :=
            'Process is referenced in in process rules and cannot be removed!';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END DELETE_PROCESS;

   PROCEDURE COLLECT_PROCESS_DEPENDENCIES (P_PROCESS_ID   IN     NUMBER,
                                           P_USER         IN     VARCHAR2,
                                           P_STATUS          OUT VARCHAR2)
   IS
      CURSOR C_PACKAGES
      IS
         SELECT SUBSTR (EXECUTION_SCRIPT,
                        1,
                        DECODE (INSTR (EXECUTION_SCRIPT,
                                       '.',
                                       1,
                                       1),
                                0, LENGTH (EXECUTION_SCRIPT),
                                  INSTR (EXECUTION_SCRIPT,
                                         '.',
                                         1,
                                         1)
                                - 1))
                   PACKAGE_NAME
           FROM XXIP_PROCESS_EXECUTION_RULES
          WHERE PROCESS_ID = P_PROCESS_ID
         UNION
         SELECT SUBSTR (VALIDATION_SCRIPT,
                        1,
                        DECODE (INSTR (VALIDATION_SCRIPT,
                                       '.',
                                       1,
                                       1),
                                0, LENGTH (VALIDATION_SCRIPT),
                                  INSTR (VALIDATION_SCRIPT,
                                         '.',
                                         1,
                                         1)
                                - 1))
                   PACKAGE_NAME
           FROM XXIP_PROCESS_VALIDATION_RULES
          WHERE PROCESS_ID = P_PROCESS_ID
         UNION
         SELECT SUBSTR (MAPPING_SCRIPT,
                        1,
                        DECODE (INSTR (MAPPING_SCRIPT,
                                       '.',
                                       1,
                                       1),
                                0, LENGTH (MAPPING_SCRIPT),
                                  INSTR (MAPPING_SCRIPT,
                                         '.',
                                         1,
                                         1)
                                - 1))
                   PACKAGE_NAME
           FROM XXIP_PROCESS_MAPPING_RULES
          WHERE PROCESS_ID = P_PROCESS_ID AND MAPPING_BASE = 'SCRIPT'
         UNION
         SELECT SUBSTR (INTERFACING_SCRIPT,
                        1,
                        DECODE (INSTR (INTERFACING_SCRIPT,
                                       '.',
                                       1,
                                       1),
                                0, LENGTH (INTERFACING_SCRIPT),
                                  INSTR (INTERFACING_SCRIPT,
                                         '.',
                                         1,
                                         1)
                                - 1))
                   PACKAGE_NAME
           FROM XXIP_PROCESS_INTERFACING_RULES
          WHERE     PROCESS_ID = P_PROCESS_ID
                AND INTERFACING_RULE_TYPE = 'SCRIPT';

      CURSOR C_OBJECT_DEPENDCIES (
         P_OBJECT_NAME    VARCHAR2)
      IS
         SELECT DISTINCT REFERENCED_OWNER, REFERENCED_NAME, REFERENCED_TYPE
           FROM ALL_DEPENDENCIES
          WHERE     NAME = P_OBJECT_NAME
                AND OWNER =
                       NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER)
                AND REFERENCED_OWNER <> 'SYS'
                AND REFERENCED_OWNER <> 'PUBLIC'
                AND (   (    REFERENCED_TYPE = 'TABLE'
                         AND REFERENCED_NAME NOT IN (SELECT SST.TABLE_NAME
                                                       FROM XXIP_SOURCE_STAGE_TABLES SST,
                                                            XXIP_SOURCE_PROCESSES ISP
                                                      WHERE     ISP.PROCESS_ID =
                                                                   P_PROCESS_ID
                                                            AND ISP.SOURCE_ID =
                                                                   SST.SOURCE_ID
                                                     UNION
                                                     SELECT TABLE_NAME
                                                       FROM XXIP_MASTER_DATA_OBJECTS))
                     OR REFERENCED_TYPE <> 'TABLE');

      CURSOR C_TABLE_TRIGGERS (
         P_TABLE_NAME     VARCHAR2,
         P_TABLE_OWNER    VARCHAR2)
      IS
         SELECT DISTINCT
                OWNER REFERENCED_OWNER,
                TRIGGER_NAME REFERENCED_NAME,
                'TRIGGER' REFERENCED_TYPE
           FROM ALL_TRIGGERS
          WHERE     TABLE_OWNER = P_TABLE_OWNER
                AND TABLE_NAME = P_TABLE_NAME
                AND STATUS = 'ENABLED'
                AND SUBSTR (TRIGGER_NAME, 1, 6) <> 'IP_TRG';

      CURSOR C_STAGE_TABLES
      IS
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_EXECUTION_RULES PER,
                XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PER.PROCESS_ID = P_PROCESS_ID
                AND PER.STAGE_TABLE_ID = SST.TABLE_ID
                AND PER.STAGE_TABLE_ID IS NOT NULL
         UNION
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_VALIDATION_RULES PVR,
                XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PVR.PROCESS_ID = P_PROCESS_ID
                AND PVR.STAGE_TABLE_ID = SST.TABLE_ID
                AND PVR.STAGE_TABLE_ID IS NOT NULL
         UNION
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_MAPPING_RULES PMR, XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PMR.PROCESS_ID = P_PROCESS_ID
                AND PMR.STAGE_TABLE_ID = SST.TABLE_ID
                AND PMR.STAGE_TABLE_ID IS NOT NULL
         UNION
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_AGGREGATION_RULES PAR,
                XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PAR.PROCESS_ID = P_PROCESS_ID
                AND PAR.STAGE_TABLE_ID = SST.TABLE_ID
                AND PAR.STAGE_TABLE_ID IS NOT NULL
         UNION
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_AGGREGATION_RULES PAR2,
                XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PAR2.PROCESS_ID = P_PROCESS_ID
                AND PAR2.AGG_TABLE_ID = SST.TABLE_ID
                AND PAR2.AGG_TABLE_ID IS NOT NULL
         UNION
         SELECT SST.TABLE_NAME
           FROM XXIP_PROCESS_INTERFACING_RULES PIR,
                XXIP_SOURCE_STAGE_TABLES SST
          WHERE     PIR.PROCESS_ID = P_PROCESS_ID
                AND PIR.STAGE_TABLE_ID = SST.TABLE_ID
                AND PIR.STAGE_TABLE_ID IS NOT NULL;

      CURSOR C_MASTER_OBJECTS
      IS
         SELECT MDO.TABLE_NAME
           FROM XXIP_PROCESS_MAPPING_RULES PMR, XXIP_MASTER_DATA_OBJECTS MDO
          WHERE     PMR.PROCESS_ID = P_PROCESS_ID
                AND PMR.MASTER_DATA_OBJECT_ID = MDO.OBJECT_ID
                AND PMR.MASTER_DATA_OBJECT_ID IS NOT NULL;
   BEGIN
      /*
      clear process dependcies
      */
      DELETE FROM XXIP_PROCESS_DEPENDENCIES
            WHERE PROCESS_ID = P_PROCESS_ID;

      COMMIT;

      /*
      get all packages referenced in the process (Done)
      */
      FOR I IN C_PACKAGES
      LOOP
         /*
      get all referenced objects for these packages
      */
         FOR J IN C_OBJECT_DEPENDCIES (I.PACKAGE_NAME)
         LOOP
            BEGIN
               INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                      REFERENCED_OWNER,
                                                      REFERENCED_NAME,
                                                      REFERENCED_TYPE,
                                                      DEPLOYMENT_ORDER,
                                                      EXPORTED_BY,
                                                      EXPORT_DATE)
                    VALUES (P_PROCESS_ID,
                            J.REFERENCED_OWNER,
                            J.REFERENCED_NAME,
                            J.REFERENCED_TYPE,
                            NULL,
                            P_USER,
                            SYSDATE);

               COMMIT;
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;

            /*
   for tables get triggers and sequences if any
   */
            IF J.REFERENCED_TYPE = 'TABLE'
            THEN
               FOR L
                  IN C_TABLE_TRIGGERS (J.REFERENCED_NAME, J.REFERENCED_OWNER)
               LOOP
                  BEGIN
                     INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                            REFERENCED_OWNER,
                                                            REFERENCED_NAME,
                                                            REFERENCED_TYPE,
                                                            DEPLOYMENT_ORDER,
                                                            EXPORTED_BY,
                                                            EXPORT_DATE)
                        SELECT DISTINCT P_PROCESS_ID,
                                        REFERENCED_OWNER,
                                        REFERENCED_NAME,
                                        REFERENCED_TYPE,
                                        NULL,
                                        P_USER,
                                        SYSDATE
                          FROM ALL_DEPENDENCIES
                         WHERE     NAME = L.REFERENCED_NAME
                               AND OWNER = L.REFERENCED_OWNER
                               AND REFERENCED_OWNER <> 'SYS'
                               AND REFERENCED_OWNER <> 'PUBLIC'
                               AND (   (    REFERENCED_TYPE = 'TABLE'
                                        AND    REFERENCED_OWNER
                                            || '.'
                                            || REFERENCED_NAME <>
                                                  J.REFERENCED_OWNER
                                               || '.'
                                               || J.REFERENCED_NAME)
                                    OR REFERENCED_TYPE <> 'TABLE');

                     COMMIT;
                  EXCEPTION
                     WHEN OTHERS
                     THEN
                        NULL;
                  END;

                  BEGIN
                     INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                            REFERENCED_OWNER,
                                                            REFERENCED_NAME,
                                                            REFERENCED_TYPE,
                                                            DEPLOYMENT_ORDER,
                                                            EXPORTED_BY,
                                                            EXPORT_DATE)
                          VALUES (P_PROCESS_ID,
                                  L.REFERENCED_OWNER,
                                  L.REFERENCED_NAME,
                                  L.REFERENCED_TYPE,
                                  NULL,
                                  P_USER,
                                  SYSDATE);

                     COMMIT;
                  EXCEPTION
                     WHEN OTHERS
                     THEN
                        NULL;
                  END;
               END LOOP;
            END IF;
         END LOOP;

         /*
   append the packages themselves to the dependencies list
   */
         BEGIN
            INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                   REFERENCED_OWNER,
                                                   REFERENCED_NAME,
                                                   REFERENCED_TYPE,
                                                   DEPLOYMENT_ORDER,
                                                   EXPORTED_BY,
                                                   EXPORT_DATE)
                 VALUES (P_PROCESS_ID,
                         NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER),
                         I.PACKAGE_NAME,
                         'PACKAGE',
                         NULL,
                         P_USER,
                         SYSDATE);

            COMMIT;
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;
      END LOOP;

      /*
     list down stage tables and their triggers and sequences
     note to get only the user defined columns not the system defined columns
     */
      FOR N IN C_STAGE_TABLES
      LOOP
         BEGIN
            INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                   REFERENCED_OWNER,
                                                   REFERENCED_NAME,
                                                   REFERENCED_TYPE,
                                                   SYSTEM_ENTITY,
                                                   DEPLOYMENT_ORDER,
                                                   EXPORTED_BY,
                                                   EXPORT_DATE)
                 VALUES (P_PROCESS_ID,
                         NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER),
                         N.TABLE_NAME,
                         'TABLE',
                         'Stage',
                         NULL,
                         P_USER,
                         SYSDATE);

            COMMIT;
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;

         FOR O
            IN C_TABLE_TRIGGERS (
                  N.TABLE_NAME,
                  NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER))
         LOOP
            BEGIN
               INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                      REFERENCED_OWNER,
                                                      REFERENCED_NAME,
                                                      REFERENCED_TYPE,
                                                      DEPLOYMENT_ORDER,
                                                      EXPORTED_BY,
                                                      EXPORT_DATE)
                  SELECT DISTINCT P_PROCESS_ID,
                                  REFERENCED_OWNER,
                                  REFERENCED_NAME,
                                  REFERENCED_TYPE,
                                  NULL,
                                  P_USER,
                                  SYSDATE
                    FROM ALL_DEPENDENCIES
                   WHERE     NAME = O.REFERENCED_NAME
                         AND OWNER = O.REFERENCED_OWNER
                         AND REFERENCED_OWNER <> 'SYS'
                         AND REFERENCED_OWNER <> 'PUBLIC'
                         AND (   (    REFERENCED_TYPE = 'TABLE'
                                  AND    REFERENCED_OWNER
                                      || '.'
                                      || REFERENCED_NAME <>
                                            NVL (
                                               SYS_CONTEXT ('USERENV',
                                                            'CURRENT_USER'),
                                               USER)
                                         || '.'
                                         || N.TABLE_NAME)
                              OR REFERENCED_TYPE <> 'TABLE');

               COMMIT;
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;

            BEGIN
               INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                      REFERENCED_OWNER,
                                                      REFERENCED_NAME,
                                                      REFERENCED_TYPE,
                                                      DEPLOYMENT_ORDER,
                                                      EXPORTED_BY,
                                                      EXPORT_DATE)
                    VALUES (P_PROCESS_ID,
                            O.REFERENCED_OWNER,
                            O.REFERENCED_NAME,
                            O.REFERENCED_TYPE,
                            NULL,
                            P_USER,
                            SYSDATE);

               COMMIT;
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;
         END LOOP;
      END LOOP;

      /*
     list down the referenced master data objects tables and their triggers and sequences
     */
      FOR Q IN C_MASTER_OBJECTS
      LOOP
         BEGIN
            INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                   REFERENCED_OWNER,
                                                   REFERENCED_NAME,
                                                   REFERENCED_TYPE,
                                                   SYSTEM_ENTITY,
                                                   DEPLOYMENT_ORDER,
                                                   EXPORTED_BY,
                                                   EXPORT_DATE)
                 VALUES (P_PROCESS_ID,
                         NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER),
                         Q.TABLE_NAME,
                         'TABLE',
                         'Master Object',
                         NULL,
                         P_USER,
                         SYSDATE);

            COMMIT;
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;

         FOR R
            IN C_TABLE_TRIGGERS (
                  Q.TABLE_NAME,
                  NVL (SYS_CONTEXT ('USERENV', 'CURRENT_USER'), USER))
         LOOP
            BEGIN
               INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                      REFERENCED_OWNER,
                                                      REFERENCED_NAME,
                                                      REFERENCED_TYPE,
                                                      DEPLOYMENT_ORDER,
                                                      EXPORTED_BY,
                                                      EXPORT_DATE)
                  SELECT DISTINCT P_PROCESS_ID,
                                  REFERENCED_OWNER,
                                  REFERENCED_NAME,
                                  REFERENCED_TYPE,
                                  NULL,
                                  P_USER,
                                  SYSDATE
                    FROM ALL_DEPENDENCIES
                   WHERE     NAME = R.REFERENCED_NAME
                         AND OWNER = R.REFERENCED_OWNER
                         AND REFERENCED_OWNER <> 'SYS'
                         AND REFERENCED_OWNER <> 'PUBLIC'
                         AND (   (    REFERENCED_TYPE = 'TABLE'
                                  AND    REFERENCED_OWNER
                                      || '.'
                                      || REFERENCED_NAME <>
                                            NVL (
                                               SYS_CONTEXT ('USERENV',
                                                            'CURRENT_USER'),
                                               USER)
                                         || '.'
                                         || Q.TABLE_NAME)
                              OR REFERENCED_TYPE <> 'TABLE');

               COMMIT;
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;

            BEGIN
               INSERT INTO XXIP_PROCESS_DEPENDENCIES (PROCESS_ID,
                                                      REFERENCED_OWNER,
                                                      REFERENCED_NAME,
                                                      REFERENCED_TYPE,
                                                      DEPLOYMENT_ORDER,
                                                      EXPORTED_BY,
                                                      EXPORT_DATE)
                    VALUES (P_PROCESS_ID,
                            R.REFERENCED_OWNER,
                            R.REFERENCED_NAME,
                            R.REFERENCED_TYPE,
                            NULL,
                            P_USER,
                            SYSDATE);

               COMMIT;
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;
         END LOOP;
      END LOOP;

      /*
      set deployment order as per the below sequence
      1- Sequences
      2- Tables
      3- Views ?
      4- Triggers
      5- Functions ?
      6- Procedures
      7- Packages
      */
      UPDATE XXIP_PROCESS_DEPENDENCIES
         SET DEPLOYMENT_ORDER =
                CASE
                   WHEN REFERENCED_TYPE = 'SEQUENCE' THEN 1
                   WHEN REFERENCED_TYPE = 'TABLE' THEN 2
                   WHEN REFERENCED_TYPE = 'VIEW' THEN 3
                   WHEN REFERENCED_TYPE = 'TRIGGER' THEN 4
                   WHEN REFERENCED_TYPE = 'FUNCTION' THEN 5
                   WHEN REFERENCED_TYPE = 'PROCEDURE' THEN 6
                   WHEN REFERENCED_TYPE = 'PACKAGE' THEN 7
                   ELSE 8
                END
       WHERE PROCESS_ID = P_PROCESS_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END COLLECT_PROCESS_DEPENDENCIES;

   PROCEDURE PREPARE_DEPLOYMENT_SCRIPTS (P_PROCESS_ID   IN     NUMBER,
                                         P_USER         IN     VARCHAR2,
                                         P_STATUS          OUT VARCHAR2)
   IS
      CURSOR C_PROCESS_DETAILS
      IS
         SELECT IIS.SOURCE_NAME, ISP.PROCESS_NAME, IIS.SOURCE_ID
           FROM XXIP_SOURCE_PROCESSES ISP, XXIP_INTEGRATION_SOURCES IIS
          WHERE     ISP.PROCESS_ID = P_PROCESS_ID
                AND ISP.SOURCE_ID = IIS.SOURCE_ID;

      CURSOR C_FLOW_DETAILS
      IS
           SELECT FLOW_NAME, FLOW_ID
             FROM XXIP_PROCESS_FLOWS
            WHERE PROCESS_ID = P_PROCESS_ID AND ENABLED_FLAG = 'Y'
         ORDER BY CREATION_DATE;

      CURSOR C_FLOW_STEPS (P_FLOW_ID NUMBER)
      IS
           SELECT STEP_ID,
                  ACTION_TYPE,
                  ACTION_RULES_ID,
                  BRANCH_STEP_ID,
                  INVOKE_ONLY_FLAG,
                  DEFERRAL_PERIOD_IN_MINUTES,
                  STEP_DESCRIPTION
             FROM XXIP_PROCESS_FLOW_STEPS
            WHERE FLOW_ID = P_FLOW_ID
         ORDER BY CREATION_DATE;

      CURSOR C_EXECUTION_RULE_DETAILS (
         P_RULE_ID      NUMBER,
         P_STEP_ID      NUMBER,
         P_SOURCE_ID    NUMBER)
      IS
         SELECT PER.EXECUTION_SCRIPT,
                XXIP_STAGES_PKG.GET_STAGE_TABLE_NAME (PER.STAGE_TABLE_ID,
                                                      P_SOURCE_ID)
                   TABLE_NAME,
                PER.STEP_ID,
                PER.FULL_DATA_SET_FLAG
           FROM XXIP_PROCESS_EXECUTION_RULES PER
          WHERE     PER.RULE_ID = P_RULE_ID
                AND PER.PROCESS_ID = P_PROCESS_ID
                AND PER.STEP_ID = P_STEP_ID;

      CURSOR C_VALIDATION_RULE_DETAILS (
         P_RULE_ID      NUMBER,
         P_STEP_ID      NUMBER,
         P_SOURCE_ID    NUMBER)
      IS
         SELECT PER.VALIDATION_SCRIPT,
                XXIP_STAGES_PKG.GET_STAGE_TABLE_NAME (PER.STAGE_TABLE_ID,
                                                      P_SOURCE_ID)
                   TABLE_NAME,
                PER.STEP_ID,
                PER.FULL_DATA_SET_FLAG
           FROM XXIP_PROCESS_VALIDATION_RULES PER
          WHERE     PER.RULE_ID = P_RULE_ID
                AND PER.PROCESS_ID = P_PROCESS_ID
                AND PER.STEP_ID = P_STEP_ID;

      CURSOR C_MAPPING_RULE_DETAILS (
         P_RULE_ID      NUMBER,
         P_STEP_ID      NUMBER,
         P_SOURCE_ID    NUMBER)
      IS
         SELECT PER.MAPPING_BASE,
                XXIP_MASTER_DATA_OBJECTS_PKG.GET_MASTER_OBJECT_NAME (
                   PER.MASTER_DATA_OBJECT_ID)
                   MASTER_OBJECT,
                PER.MAPPING_SCRIPT,
                PER.STEP_ID,
                PER.FULL_DATA_SET_FLAG,
                XXIP_STAGES_PKG.GET_STAGE_TABLE_NAME (PER.STAGE_TABLE_ID,
                                                      P_SOURCE_ID)
                   TABLE_NAME,
                (SELECT RETURN_ATTRIBUTE_NAME
                   FROM XXIP_MAPPING_RULE_ATTRIBS MRA
                  WHERE     MRA.RULE_ID = PER.RULE_ID
                        AND PER.MAPPING_BASE = 'SCRIPT'
                        AND MRA.ATTRIBUTE_ROLE = 'RETURN')
                   RETURN_ATTRIBUTE_NAME
           FROM XXIP_PROCESS_MAPPING_RULES PER
          WHERE     PER.RULE_ID = P_RULE_ID
                AND PER.PROCESS_ID = P_PROCESS_ID
                AND PER.STEP_ID = P_STEP_ID;

      CURSOR C_MAPPING_RULE_ATTRIBUTES (
         P_RULE_ID    NUMBER)
      IS
         SELECT ATTRIBUTE_ROLE,
                XXIP_MASTER_DATA_OBJECTS_PKG.GET_ATTRIBUTE_NAME (
                   MASTER_OBJECT_ATTRIBUTE_ID)
                   MASTER_ATTRIBUTE_NAME,
                RETURN_ATTRIBUTE_NAME,
                XXIP_STAGES_PKG.GET_ATTRIBUTE_NAME (STAGE_ATTRIBUTE_ID)
                   STAGE_ATTRIBUTE,
                DEFAULT_VALUE
           FROM XXIP_MAPPING_RULE_ATTRIBS
          WHERE RULE_ID = P_RULE_ID;

      CURSOR C_AGGREGATION_RULE_DETAILS (
         P_RULE_ID      NUMBER,
         P_STEP_ID      NUMBER,
         P_SOURCE_ID    NUMBER)
      IS
         SELECT XXIP_STAGES_PKG.GET_STAGE_TABLE_NAME (PER.STAGE_TABLE_ID,
                                                      P_SOURCE_ID)
                   TABLE_NAME,
                STEP_ID,
                AGG_TABLE_NAME,
                FULL_DATA_SET_FLAG
           FROM XXIP_PROCESS_AGGREGATION_RULES PER
          WHERE     PER.RULE_ID = P_RULE_ID
                AND PER.PROCESS_ID = P_PROCESS_ID
                AND PER.STEP_ID = P_STEP_ID;

      CURSOR C_AGGREGATION_RULE_ATTRIBUTES (
         P_RULE_ID    NUMBER)
      IS
         SELECT AGGREGATION_LEVEL,
                XXIP_STAGES_PKG.GET_ATTRIBUTE_NAME (STAGE_ATTRIBUTE_ID)
                   STAGE_ATTRIBUTE,
                AGGREGATION_FUNCTION
           FROM XXIP_AGGREGATION_RULE_ATTRIBS
          WHERE RULE_ID = P_RULE_ID;

      CURSOR C_STEP_TRANSITIONS (
         P_FLOW_ID    NUMBER)
      IS
         SELECT PFS.STEP_DESCRIPTION FROM_STEP,
                RETURN_STATUS,
                PFS2.STEP_DESCRIPTION TO_STEP,
                TRANSITION_BASE
           FROM XXIP_FLOW_STEP_TRANSITIONS FST,
                XXIP_PROCESS_FLOW_STEPS PFS,
                XXIP_PROCESS_FLOW_STEPS PFS2
          WHERE     FST.STEP_ID = PFS.STEP_ID
                AND FST.TO_STEP_ID = PFS2.STEP_ID
                AND PFS.FLOW_ID = P_FLOW_ID;

      V_SCRIPT          BLOB;
      V_STRING_BUFFER   VARCHAR2 (32000);
   BEGIN
      DELETE FROM XXIP_PROCESS_DEPLOYMENT_SCRIPTS
            WHERE PROCESS_ID = P_PROCESS_ID;

      FOR I IN C_PROCESS_DETAILS
      LOOP
         DBMS_LOB.CREATETEMPORARY (LOB_LOC   => V_SCRIPT,
                                   CACHE     => TRUE,
                                   DUR       => DBMS_LOB.SESSION);

         DBMS_LOB.OPEN (V_SCRIPT, DBMS_LOB.LOB_READWRITE);
         V_STRING_BUFFER :=
               'DECLARE
   V_SOURCE_ID    NUMBER := 0;
   V_PROCESS_ID   NUMBER := 0;
   V_FLOW_VERSION_NUMBER NUMBER := 0;
   V_FLOW_ID NUMBER := 0;
   V_STEP_ID NUMBER := 0;
   V_RULE_ID NUMBER := 0;
   V_ATTRIBUTE_ID NUMBER := 0;
   V_TRANSITION_ID NUMBER := 0;
   V_STATUS       VARCHAR2 (32000) := NULL;
BEGIN
   BEGIN
      SELECT SOURCE_ID
        INTO V_SOURCE_ID
        FROM XXIP_INTEGRATION_SOURCES
       WHERE SOURCE_NAME = '''
            || I.SOURCE_NAME
            || ''' AND ROWNUM = 1;
   EXCEPTION
      WHEN OTHERS
      THEN
         V_SOURCE_ID := 0;
   END;

   IF V_SOURCE_ID = 0
   THEN
      XXIP_SOURCES_PKG.CREATE_SOURCE (P_SOURCE_NAME   => '''
            || I.SOURCE_NAME
            || ''',
                                      P_USER          => V (''APP_USER''),
                                      P_SOURCE_ID     => V_SOURCE_ID,
                                      P_STATUS        => V_STATUS);
   END IF;

   IF V_SOURCE_ID > 0
   THEN
      BEGIN
         SELECT PROCESS_ID
           INTO V_PROCESS_ID
           FROM XXIP_SOURCE_PROCESSES
          WHERE PROCESS_NAME = '''
            || I.PROCESS_NAME
            || ''' AND ROWNUM = 1;
      EXCEPTION
         WHEN OTHERS
         THEN
            V_PROCESS_ID := 0;
      END;

      IF V_PROCESS_ID = 0
      THEN
         XXIP_PROCESSES_PKG.CREATE_PROCESS (
            P_SOURCE_ID      => V_SOURCE_ID,
            P_PROCESS_NAME   => '''
            || I.PROCESS_NAME
            || ''',
            P_USER           => V (''APP_USER''),
            P_PROCESS_ID     => V_PROCESS_ID,
            P_STATUS         => V_STATUS);
      END IF;

      IF V_PROCESS_ID > 0
      THEN ';
         DBMS_LOB.WRITEAPPEND (
            LOB_LOC   => V_SCRIPT,
            AMOUNT    => LENGTH (V_STRING_BUFFER),
            BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

         FOR J IN C_FLOW_DETAILS
         LOOP
            V_STRING_BUFFER :=
                  'BEGIN
   SELECT NVL (MAX (NVL (VERSION_NUMBER, 1)), 1) + 1
     INTO V_FLOW_VERSION_NUMBER
     FROM XXIP_PROCESS_FLOWS
    WHERE FLOW_NAME = '''
               || J.FLOW_NAME
               || ''' AND PROCESS_ID = V_PROCESS_ID;
EXCEPTION
   WHEN OTHERS
   THEN
      V_FLOW_VERSION_NUMBER := 1;
END;

   XXIP_FLOWS_PKG.CREATE_PROCESS_FLOW (
      P_PROCESS_ID       => V_PROCESS_ID,
      P_FLOW_NAME        => '''
               || J.FLOW_NAME
               || ''',
      P_VERSION_NUMBER   => V_FLOW_VERSION_NUMBER,
      P_USER             => V (''APP_USER''), 
      P_FLOW_ID => V_FLOW_ID, 
      P_STATUS => V_STATUS);

      IF V_FLOW_ID > 0
      THEN ';
            DBMS_LOB.WRITEAPPEND (
               LOB_LOC   => V_SCRIPT,
               AMOUNT    => LENGTH (V_STRING_BUFFER),
               BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

            FOR L IN C_FLOW_STEPS (J.FLOW_ID)
            LOOP
               V_STRING_BUFFER :=
                     ' V_STEP_ID := 0;
   XXIP_FLOWS_PKG.CREATE_PROCESS_FLOW_STEP (
      P_FLOW_ID                      => V_FLOW_ID,
      P_STEP_DESCRIPTION             => '''
                  || L.STEP_DESCRIPTION
                  || ''',
      P_ACTION_TYPE                  => '''
                  || L.ACTION_TYPE
                  || ''',
      P_INVOKE_ONLY_FLAG             => '''
                  || L.INVOKE_ONLY_FLAG
                  || ''',
      P_DEFERRAL_PERIOD_IN_MINUTES   => '
                  || L.DEFERRAL_PERIOD_IN_MINUTES
                  || ',
      P_USER                         => V (''APP_USER''),
      P_STEP_ID                      => V_STEP_ID,
      P_STATUS                       => V_STATUS); ';
               DBMS_LOB.WRITEAPPEND (
                  LOB_LOC   => V_SCRIPT,
                  AMOUNT    => LENGTH (V_STRING_BUFFER),
                  BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

               IF L.ACTION_TYPE = 'EXECUTE'
               THEN
                  FOR N
                     IN C_EXECUTION_RULE_DETAILS (
                           P_RULE_ID     => L.ACTION_RULES_ID,
                           P_STEP_ID     => L.STEP_ID,
                           P_SOURCE_ID   => I.SOURCE_ID)
                  LOOP
                     V_STRING_BUFFER :=
                           'V_RULE_ID := 0;
                     XXIP_EXECUTION_RULES_PKG.CREATE_RULE (P_PROCESS_ID => V_PROCESS_ID,
                                         P_STEP_ID => V_STEP_ID,
                                         P_STAGE_TABLE_ID => XXIP_STAGES_PKG.GET_STAGE_TABLE_ID ( '''
                        || N.TABLE_NAME
                        || ''', V_SOURCE_ID ),
                                         P_FULL_DATA_SET_FLAG => '''
                        || N.FULL_DATA_SET_FLAG
                        || ''',
                                         P_EXECUTION_SCRIPT => '''
                        || N.EXECUTION_SCRIPT
                        || ''',
                                         P_USER=> V (''APP_USER''),
                                         P_RULE_ID => V_RULE_ID,
                                         P_STATUS => V_STATUS);';

                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
                  END LOOP;
               ELSIF L.ACTION_TYPE = 'VALIDATE'
               THEN
                  FOR N
                     IN C_VALIDATION_RULE_DETAILS (
                           P_RULE_ID     => L.ACTION_RULES_ID,
                           P_STEP_ID     => L.STEP_ID,
                           P_SOURCE_ID   => I.SOURCE_ID)
                  LOOP
                     V_STRING_BUFFER :=
                           'V_RULE_ID := 0;
                     XXIP_VALIDATION_RULES_PKG.CREATE_RULE (P_PROCESS_ID => V_PROCESS_ID,
                                         P_STEP_ID => V_STEP_ID,
                                         P_STAGE_TABLE_ID => XXIP_STAGES_PKG.GET_STAGE_TABLE_ID ( '''
                        || N.TABLE_NAME
                        || ''', V_SOURCE_ID ),
                                         P_FULL_DATA_SET_FLAG => '''
                        || N.FULL_DATA_SET_FLAG
                        || ''',
                                         P_VALIDATION_SCRIPT => '''
                        || N.VALIDATION_SCRIPT
                        || ''',
                                         P_USER=> V (''APP_USER''),
                                         P_RULE_ID => V_RULE_ID,
                                         P_STATUS => V_STATUS);';

                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
                  END LOOP;
               ELSIF L.ACTION_TYPE = 'MAP'
               THEN
                  FOR N
                     IN C_MAPPING_RULE_DETAILS (
                           P_RULE_ID     => L.ACTION_RULES_ID,
                           P_STEP_ID     => L.STEP_ID,
                           P_SOURCE_ID   => I.SOURCE_ID)
                  LOOP
                     V_STRING_BUFFER :=
                           'V_RULE_ID := 0;
                     XXIP_MAPPING_RULES_PKG.CREATE_RULE (P_PROCESS_ID => V_PROCESS_ID,
                                         P_STEP_ID => V_STEP_ID,
                                         P_STAGE_TABLE_ID => XXIP_STAGES_PKG.GET_STAGE_TABLE_ID ( '''
                        || N.TABLE_NAME
                        || ''', V_SOURCE_ID ),
                                         P_FULL_DATA_SET_FLAG => '''
                        || N.FULL_DATA_SET_FLAG
                        || ''',
                                         P_MAPPING_BASE => '''
                        || N.MAPPING_BASE
                        || ''',
                                         P_RETURN_ATTRIBUTE_NAME => '''
                        || N.RETURN_ATTRIBUTE_NAME
                        || ''',
                                         P_MASTER_DATA_OBJECT_ID => XXIP_MASTER_DATA_OBJECTS_PKG.GET_MASTER_OBJECT_ID ( '''
                        || N.MASTER_OBJECT
                        || ''' ),
                                         P_MAPPING_SCRIPT => '''
                        || N.MAPPING_SCRIPT
                        || ''',
                                         P_USER => V (''APP_USER''),
                                         P_RULE_ID => V_RULE_ID,
                                         P_STATUS => V_STATUS); ';
                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

                     IF N.MAPPING_BASE <> 'SCRIPT'
                     THEN
                        V_STRING_BUFFER := 'IF V_RULE_ID > 0 THEN ';

                        DBMS_LOB.WRITEAPPEND (
                           LOB_LOC   => V_SCRIPT,
                           AMOUNT    => LENGTH (V_STRING_BUFFER),
                           BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

                        FOR O
                           IN C_MAPPING_RULE_ATTRIBUTES (
                                 P_RULE_ID   => L.ACTION_RULES_ID)
                        LOOP
                           V_STRING_BUFFER :=
                                 'V_ATTRIBUTE_ID := 0;
                           XXIP_MAPPING_RULES_PKG.ADD_ATTRIBUTE (
      P_RULE_ID                      => V_RULE_ID,
      P_ATTRIBUTE_ROLE               => '''
                              || O.ATTRIBUTE_ROLE
                              || ''',
      P_MASTER_OBJECT_ATTRIBUTE_ID   => XXIP_MASTER_DATA_OBJECTS_PKG.GET_ATTRIBUTE_ID ( '''
                              || O.MASTER_ATTRIBUTE_NAME
                              || ''' ),
      P_STAGE_ATTRIBUTE_ID   => XXIP_STAGES_PKG.GET_ATTRIBUTE_ID ( '''
                              || O.STAGE_ATTRIBUTE
                              || ''' ),
      P_DEFAULT_VALUE      => '''
                              || O.DEFAULT_VALUE
                              || ''',
      P_RETURN_ATTRIBUTE_NAME  => '''
                              || O.RETURN_ATTRIBUTE_NAME
                              || ''',
      P_USER  => V (''APP_USER''),
      P_ATTRIBUTE_ID  => V_ATTRIBUTE_ID,
      P_STATUS => V_STATUS); ';

                           DBMS_LOB.WRITEAPPEND (
                              LOB_LOC   => V_SCRIPT,
                              AMOUNT    => LENGTH (V_STRING_BUFFER),
                              BUFFER    => UTL_RAW.CAST_TO_RAW (
                                             V_STRING_BUFFER));
                        END LOOP;

                        V_STRING_BUFFER := 'END IF; ';
                        DBMS_LOB.WRITEAPPEND (
                           LOB_LOC   => V_SCRIPT,
                           AMOUNT    => LENGTH (V_STRING_BUFFER),
                           BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
                     END IF;
                  END LOOP;
               ELSIF L.ACTION_TYPE = 'AGGREGATE'
               THEN
                  FOR N
                     IN C_AGGREGATION_RULE_DETAILS (
                           P_RULE_ID     => L.ACTION_RULES_ID,
                           P_STEP_ID     => L.STEP_ID,
                           P_SOURCE_ID   => I.SOURCE_ID)
                  LOOP
                     V_STRING_BUFFER :=
                           'V_RULE_ID := 0;
                     XXIP_AGGREGATION_RULES_PKG.CREATE_RULE (P_PROCESS_ID => V_PROCESS_ID,
                                         P_STEP_ID => V_STEP_ID,
                                         P_STAGE_TABLE_ID => XXIP_STAGES_PKG.GET_STAGE_TABLE_ID ( '''
                        || N.TABLE_NAME
                        || ''', V_SOURCE_ID ),
                                         P_FULL_DATA_SET_FLAG => '''
                        || N.FULL_DATA_SET_FLAG
                        || ''',
                                         P_AGG_TABLE_NAME => '''
                        || N.AGG_TABLE_NAME
                        || ''',
                                         P_USER => V (''APP_USER''),
                                         P_RULE_ID => V_RULE_ID,
                                         P_STATUS => V_STATUS); ';
                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

                     V_STRING_BUFFER := 'IF V_RULE_ID > 0 THEN ';
                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

                     FOR O
                        IN C_AGGREGATION_RULE_ATTRIBUTES (
                              P_RULE_ID   => L.ACTION_RULES_ID)
                     LOOP
                        V_STRING_BUFFER :=
                              'V_ATTRIBUTE_ID := 0;
                           XXIP_AGGREGATION_RULES_PKG.ADD_ATTRIBUTE (
      P_RULE_ID                      => V_RULE_ID,
      P_AGGREGATION_FUNCTION               => '''
                           || O.AGGREGATION_FUNCTION
                           || ''',
      P_STAGE_ATTRIBUTE_ID   => XXIP_STAGES_PKG.GET_ATTRIBUTE_ID ( '''
                           || O.STAGE_ATTRIBUTE
                           || ''' ),
      P_USER  => V (''APP_USER''),
      P_ATTRIBUTE_ID  => V_ATTRIBUTE_ID,
      P_STATUS => V_STATUS); ';

                        DBMS_LOB.WRITEAPPEND (
                           LOB_LOC   => V_SCRIPT,
                           AMOUNT    => LENGTH (V_STRING_BUFFER),
                           BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
                     END LOOP;

                     V_STRING_BUFFER := 'END IF; ';
                     DBMS_LOB.WRITEAPPEND (
                        LOB_LOC   => V_SCRIPT,
                        AMOUNT    => LENGTH (V_STRING_BUFFER),
                        BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
                  END LOOP;
               END IF;
            END LOOP;

            /**/
            FOR Q IN C_STEP_TRANSITIONS (P_FLOW_ID => J.FLOW_ID)
            LOOP
               V_STRING_BUFFER :=
                     ' V_TRANSITION_ID := 0;
               XXIP_FLOWS_PKG.ADD_FLOW_STEP_TRANSITIONS (
      P_STEP_ID  => XXIP_FLOWS_PKG.GET_STEP_ID (P_FLOW_ID => V_FLOW_ID, P_STEP_DESCRIPTION => '''
                  || Q.FROM_STEP
                  || '''),
      P_TRANSITION_BASE => '''
                  || Q.TRANSITION_BASE
                  || ''',
      P_RETURN_STATUS => '''
                  || Q.RETURN_STATUS
                  || ''',
      P_TO_STEP_ID  => XXIP_FLOWS_PKG.GET_STEP_ID (P_FLOW_ID => V_FLOW_ID, P_STEP_DESCRIPTION => '''
                  || Q.TO_STEP
                  || '''),
      P_USER  => V (''APP_USER''),
      P_TRANSITION_ID => V_TRANSITION_ID,
      P_STATUS => V_STATUS);';
               DBMS_LOB.WRITEAPPEND (
                  LOB_LOC   => V_SCRIPT,
                  AMOUNT    => LENGTH (V_STRING_BUFFER),
                  BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
            END LOOP;

            V_STRING_BUFFER := ' END IF;';
            DBMS_LOB.WRITEAPPEND (
               LOB_LOC   => V_SCRIPT,
               AMOUNT    => LENGTH (V_STRING_BUFFER),
               BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));
         END LOOP;

         V_STRING_BUFFER := ' END IF;
   END IF;
END;';
         DBMS_LOB.WRITEAPPEND (
            LOB_LOC   => V_SCRIPT,
            AMOUNT    => LENGTH (V_STRING_BUFFER),
            BUFFER    => UTL_RAW.CAST_TO_RAW (V_STRING_BUFFER));

         DBMS_LOB.CLOSE (V_SCRIPT);

         INSERT INTO XXIP_PROCESS_DEPLOYMENT_SCRIPTS (PROCESS_ID,
                                                      FILE_NAME,
                                                      MIME_TYPE,
                                                      FILE_CONTENT,
                                                      CREATION_DATE,
                                                      CREATED_BY)
              VALUES (P_PROCESS_ID,
                      I.PROCESS_NAME || '.txt',
                      'text/plain',
                      V_SCRIPT,
                      SYSDATE,
                      P_USER);

         COMMIT;
      END LOOP;

      DBMS_LOB.FREETEMPORARY (V_SCRIPT);
      COMMIT;
   END PREPARE_DEPLOYMENT_SCRIPTS;

   PROCEDURE IMPORT_PROCESS_DEFINITION (P_FILE_CONTENT   IN     BLOB,
                                        P_STATUS            OUT VARCHAR2)
   IS
      V_FILE_CLOB      CLOB;
      V_FILE_SIZE      INTEGER := DBMS_LOB.LOBMAXSIZE;
      V_DEST_OFFSET    INTEGER := 1;
      V_SRC_OFFSET     INTEGER := 1;
      V_BLOB_CSID      NUMBER := DBMS_LOB.DEFAULT_CSID;
      V_LANG_CONTEXT   NUMBER := DBMS_LOB.DEFAULT_LANG_CTX;
      V_WARNING        INTEGER;
      V_STATUS         VARCHAR2 (32000) := NULL;
   BEGIN
    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '1');
      BEGIN
         DBMS_LOB.CREATETEMPORARY (V_FILE_CLOB, TRUE);
    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '2');

         DBMS_LOB.CONVERTTOCLOB (V_FILE_CLOB,
                                 P_FILE_CONTENT,
                                 V_FILE_SIZE,
                                 V_DEST_OFFSET,
                                 V_SRC_OFFSET,
                                 V_BLOB_CSID,
                                 V_LANG_CONTEXT,
                                 V_WARNING);
                                 
    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '3');
         V_STATUS := 'SUCCESS';
      EXCEPTION
         WHEN OTHERS
         THEN
            V_STATUS :=
                  DBMS_UTILITY.FORMAT_ERROR_STACK
               || ' - '
               || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
      END;

    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '4');
      IF NVL (V_STATUS, 'ERROR') = 'SUCCESS'
      THEN
         BEGIN
         
    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '5');
            EXECUTE IMMEDIATE V_FILE_CLOB;

    XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', '6');
            V_STATUS := 'SUCCESS';
         EXCEPTION
            WHEN OTHERS
            THEN
               V_STATUS :=
                     DBMS_UTILITY.FORMAT_ERROR_STACK
                  || ' - '
                  || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
         END;
      END IF;

      XXIP_DEBUG ('IMPORT_PROCESS_DEFINITION', V_STATUS);
      P_STATUS := V_STATUS;
   END IMPORT_PROCESS_DEFINITION;
END XXIP_PROCESSES_PKG;
/
