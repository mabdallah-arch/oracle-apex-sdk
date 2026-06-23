CREATE OR REPLACE PACKAGE APPS.XXIP_SOURCES_PKG
AS
   PROCEDURE CREATE_SOURCE (P_SOURCE_NAME   IN     VARCHAR2,
                            P_USER          IN     VARCHAR2,
                            P_SOURCE_ID        OUT NUMBER,
                            P_STATUS           OUT VARCHAR2);

   PROCEDURE RENAME_SOURCE (P_SOURCE_ID     IN     NUMBER,
                            P_SOURCE_NAME   IN     VARCHAR2,
                            P_USER          IN     VARCHAR2,
                            P_STATUS           OUT VARCHAR2);

   PROCEDURE ENABLE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                            P_USER        IN     VARCHAR2,
                            P_STATUS         OUT VARCHAR2);

   PROCEDURE DISABLE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                             P_USER        IN     VARCHAR2,
                             P_STATUS         OUT VARCHAR2);

   PROCEDURE DELETE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                            P_USER        IN     VARCHAR2,
                            P_STATUS         OUT VARCHAR2);
END XXIP_SOURCES_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXIP_SOURCES_PKG
AS
   PROCEDURE CREATE_SOURCE (P_SOURCE_NAME   IN     VARCHAR2,
                            P_USER          IN     VARCHAR2,
                            P_SOURCE_ID        OUT NUMBER,
                            P_STATUS           OUT VARCHAR2)
   IS
      V_SOURCE_ID       NUMBER := 0;
      L_SOURCE_EXISTS   NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO L_SOURCE_EXISTS
           FROM XXIP_INTEGRATION_SOURCES
          WHERE     1 = 1
                AND REGEXP_REPLACE (
                       REGEXP_REPLACE (LOWER (SOURCE_NAME), '[0-9]', ''),
                       ' {1,}',
                       '') =
                       REGEXP_REPLACE (
                          REGEXP_REPLACE (LOWER (P_SOURCE_NAME), '[0-9]', ''),
                          ' {1,}',
                          '');
      END;

      IF L_SOURCE_EXISTS > 0
      THEN
         P_STATUS := 'The provided source name already exists.';
      ELSE
            INSERT INTO XXIP_INTEGRATION_SOURCES (SOURCE_NAME,
                                                  ENABLED_FLAG,
                                                  CREATED_BY,
                                                  CREATION_DATE,
                                                  LAST_UPDATED_BY,
                                                  LAST_UPDATE_DATE)
                 VALUES (P_SOURCE_NAME,
                         'Y',
                         P_USER,
                         SYSDATE,
                         P_USER,
                         SYSDATE)
              RETURNING SOURCE_ID
                   INTO V_SOURCE_ID;

            COMMIT;
            P_SOURCE_ID := V_SOURCE_ID;
            P_STATUS := 'SUCCESS';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END CREATE_SOURCE;

   PROCEDURE RENAME_SOURCE (P_SOURCE_ID     IN     NUMBER,
                            P_SOURCE_NAME   IN     VARCHAR2,
                            P_USER          IN     VARCHAR2,
                            P_STATUS           OUT VARCHAR2)
   IS
      L_SOURCE_EXISTS   NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO L_SOURCE_EXISTS
           FROM XXIP_INTEGRATION_SOURCES
          WHERE     1 = 1
                AND REGEXP_REPLACE (
                       REGEXP_REPLACE (LOWER (SOURCE_NAME), '[0-9]', ''),
                       ' {1,}',
                       '') =
                       REGEXP_REPLACE (
                          REGEXP_REPLACE (LOWER (P_SOURCE_NAME), '[0-9]', ''),
                          ' {1,}',
                          '');
      END;

      IF L_SOURCE_EXISTS > 0
      THEN
         P_STATUS := 'Source name is already exists!';
      ELSE
            UPDATE XXIP_INTEGRATION_SOURCES
               SET SOURCE_NAME = P_SOURCE_NAME,
                   LAST_UPDATED_BY = P_USER,
                   LAST_UPDATE_DATE = SYSDATE
             WHERE SOURCE_ID = P_SOURCE_ID;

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
   END RENAME_SOURCE;

   PROCEDURE ENABLE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                            P_USER        IN     VARCHAR2,
                            P_STATUS         OUT VARCHAR2)
   IS
      L_SOURCE_STATUS_CHK   NUMBER;
      L_VALID_PROCESS       NUMBER;
   BEGIN
      BEGIN
         SELECT COUNT (*)
           INTO L_SOURCE_STATUS_CHK
           FROM XXIP_INTEGRATION_SOURCES
          WHERE 1 = 1 AND SOURCE_ID = P_SOURCE_ID AND ENABLED_FLAG = 'Y';
      END;

      IF L_SOURCE_STATUS_CHK > 0
      THEN
         P_STATUS := 'Source is already Enabled!';
      ELSE
         BEGIN
            SELECT COUNT (*)
              INTO L_VALID_PROCESS
              FROM XXIP_SOURCE_PROCESSES
             WHERE     SOURCE_ID = P_SOURCE_ID
                   AND ENABLED_FLAG = 'Y'
                   AND UPPER (VALIDATION_STATUS) = 'SUCCESS';
         END;

         IF L_VALID_PROCESS > 0
         THEN
               UPDATE XXIP_INTEGRATION_SOURCES
                  SET ENABLED_FLAG = 'Y',
                      LAST_UPDATED_BY = P_USER,
                      LAST_UPDATE_DATE = SYSDATE
                WHERE SOURCE_ID = P_SOURCE_ID;

               COMMIT;
               P_STATUS := 'SUCCESS';
         ELSIF L_VALID_PROCESS = 0
         THEN
            P_STATUS :=
               'This soucre does not have an enabled and valid process !';
         END IF;
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END ENABLE_SOURCE;

   PROCEDURE DISABLE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                             P_USER        IN     VARCHAR2,
                             P_STATUS         OUT VARCHAR2)
   IS
      L_SOURCE_STATUS_CHK   VARCHAR2 (1);
   BEGIN
      BEGIN
         SELECT 'Y'                     -- Check if source is already disabled
           INTO L_SOURCE_STATUS_CHK
           FROM XXIP_INTEGRATION_SOURCES
          WHERE 1 = 1 AND SOURCE_ID = P_SOURCE_ID AND ENABLED_FLAG = 'N';
      EXCEPTION
         WHEN OTHERS
         THEN
            L_SOURCE_STATUS_CHK := 'N';
      END;

      IF L_SOURCE_STATUS_CHK = 'N'
      THEN
         BEGIN
            SELECT 'Y'            --Check if Source is used in running process
              INTO L_SOURCE_STATUS_CHK
              FROM XXIP_SOURCE_PROCESSES XIP, XXIP_PROCESS_RUNS XPR
             WHERE     1 = 1
                   AND XIP.SOURCE_ID = P_SOURCE_ID
                   AND XIP.PROCESS_ID = XPR.PROCESS_ID --AND XPR.RUN_MODE = '' -- To be added --Running --defeard
                                                      --AND XPR.RUN_STATUS = ''
            ;
         EXCEPTION
            WHEN OTHERS
            THEN
               L_SOURCE_STATUS_CHK := 'N';
         END;

         IF L_SOURCE_STATUS_CHK = 'N'
         THEN
            BEGIN
               SELECT 'Y'
                 INTO L_SOURCE_STATUS_CHK
                 FROM XXIP_SOURCE_PROCESSES
                WHERE SOURCE_ID = P_SOURCE_ID AND ENABLED_FLAG = 'Y';
            EXCEPTION
               WHEN TOO_MANY_ROWS
               THEN
                  L_SOURCE_STATUS_CHK := 'Y';
               WHEN OTHERS
               THEN
                  L_SOURCE_STATUS_CHK := 'N';
            END;

            IF L_SOURCE_STATUS_CHK = 'N'
            THEN
                  UPDATE XXIP_INTEGRATION_SOURCES
                     SET ENABLED_FLAG = 'N',
                         LAST_UPDATED_BY = P_USER,
                         LAST_UPDATE_DATE = SYSDATE
                   WHERE SOURCE_ID = P_SOURCE_ID;

                  COMMIT;
                  P_STATUS := 'SUCCESS';
            ELSIF L_SOURCE_STATUS_CHK <> 'N'
            THEN
               P_STATUS :=
                  'Cannot disable while the sourse is having a process defined';
            END IF;
         ELSIF L_SOURCE_STATUS_CHK <> 'N'
         THEN
            P_STATUS :=
               'A process for this source is in run Status, Cannot disable!';
         END IF;
      ELSIF L_SOURCE_STATUS_CHK <> 'N'
      THEN
         P_STATUS := 'Source is already Disabled!';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END DISABLE_SOURCE;

   PROCEDURE DELETE_SOURCE (P_SOURCE_ID   IN     NUMBER,
                            P_USER        IN     VARCHAR2,
                            P_STATUS         OUT VARCHAR2)
   IS
      /*Delete source can't be done while having history */
      L_SOURCE_STATUS_CHK   VARCHAR2 (1);
   BEGIN
      BEGIN
         SELECT 'N'                      -- Check if source is already deleted
           INTO L_SOURCE_STATUS_CHK
           FROM XXIP_INTEGRATION_SOURCES
          WHERE 1 = 1 AND SOURCE_ID = P_SOURCE_ID;
      EXCEPTION
         WHEN OTHERS
         THEN
            L_SOURCE_STATUS_CHK := 'Y';
      END;

      IF L_SOURCE_STATUS_CHK = 'N'
      THEN
         BEGIN
            SELECT 'Y'            --Check if Source is used in running process
              INTO L_SOURCE_STATUS_CHK
              FROM XXIP_SOURCE_PROCESSES XIP, XXIP_PROCESS_RUNS XPR
             WHERE     1 = 1
                   AND XIP.SOURCE_ID = P_SOURCE_ID
                   AND XIP.PROCESS_ID = XPR.PROCESS_ID --AND XPR.RUN_MODE = '' -- To be added --Running --defeard
                                                      --AND XPR.RUN_STATUS = ''
            ;
         EXCEPTION
            WHEN OTHERS
            THEN
               L_SOURCE_STATUS_CHK := 'N';
         END;

         IF L_SOURCE_STATUS_CHK = 'N'
         THEN
            BEGIN
               SELECT 'Y'                 --Check if Source is used in Process
                 INTO L_SOURCE_STATUS_CHK
                 FROM XXIP_SOURCE_PROCESSES XIP
                WHERE 1 = 1 AND XIP.SOURCE_ID = P_SOURCE_ID;
            EXCEPTION
               WHEN OTHERS
               THEN
                  L_SOURCE_STATUS_CHK := 'N';
            END;

            IF L_SOURCE_STATUS_CHK = 'N'
            THEN
               BEGIN
                  SELECT 'Y'
                    INTO L_SOURCE_STATUS_CHK
                    FROM XXIP_SOURCE_STAGE_TABLES
                   WHERE SOURCE_ID = P_SOURCE_ID;
               EXCEPTION
                  WHEN OTHERS
                  THEN
                     L_SOURCE_STATUS_CHK := 'N';
               END;

               IF L_SOURCE_STATUS_CHK = 'N'
               THEN
                     DELETE FROM XXIP_INTEGRATION_SOURCES
                           WHERE SOURCE_ID = P_SOURCE_ID;

                     COMMIT;
                     P_STATUS := 'SUCCESS';
               ELSIF L_SOURCE_STATUS_CHK <> 'N'
               THEN
                  P_STATUS :=
                     'A process for this source is still running, Cannot delete!';
               END IF;
            ELSIF L_SOURCE_STATUS_CHK <> 'N'
            THEN
               P_STATUS :=
                  --'A process for this source is still running, Cannot delete!';
                  ' Cannot delete this source while having a stage table!';
            END IF;
         ELSIF L_SOURCE_STATUS_CHK <> 'N'
         THEN
            P_STATUS := --               'A process for this source is still running, Cannot delete!';
                       ' Cannot delete this source while having A process!';
         END IF;
      ELSIF L_SOURCE_STATUS_CHK = 'Y'
      THEN
         P_STATUS := 'Source is already deleted!';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END DELETE_SOURCE;
END XXIP_SOURCES_PKG;
/
