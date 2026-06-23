CREATE OR REPLACE PACKAGE APPS.XXINV_SERIALS_UTILS_PKG
AS
   FUNCTION B36_TO_DEC (P_STR IN VARCHAR2)
      RETURN NUMBER
      DETERMINISTIC;

   FUNCTION DEC_TO_B36 (P_DEC IN NUMBER, P_LEN IN NUMBER)
      RETURN VARCHAR2
      DETERMINISTIC;

   PROCEDURE EXPAND_SERIAL_RANGES;

   PROCEDURE GENERATE_TRACKING_EXPORT_FILE (P_USER IN VARCHAR2);
END XXINV_SERIALS_UTILS_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXINV_SERIALS_UTILS_PKG
AS
   FUNCTION B36_TO_DEC (P_STR IN VARCHAR2)
      RETURN NUMBER
      DETERMINISTIC
   IS
      L_ALPHABET   VARCHAR2 (36) := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      L_DEC        NUMBER := 0;
   BEGIN
      FOR I IN 1 .. LENGTH (P_STR)
      LOOP
         L_DEC :=
              L_DEC * 36
            + (INSTR (L_ALPHABET, UPPER (SUBSTR (P_STR, I, 1))) - 1);
      END LOOP;

      RETURN L_DEC;
   END B36_TO_DEC;

   FUNCTION DEC_TO_B36 (P_DEC IN NUMBER, P_LEN IN NUMBER)
      RETURN VARCHAR2
      DETERMINISTIC
   IS
      L_ALPHABET   VARCHAR2 (36) := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      L_NUM        NUMBER := P_DEC;
      L_RES        VARCHAR2 (255) := 'Inventory Serials';
   BEGIN
      LOOP
         L_RES := SUBSTR (L_ALPHABET, MOD (L_NUM, 36) + 1, 1) || L_RES;
         L_NUM := TRUNC (L_NUM / 36);
         EXIT WHEN L_NUM = 0;
      END LOOP;

      RETURN LPAD (L_RES, P_LEN, '0');
   END DEC_TO_B36;

   PROCEDURE EXPAND_SERIAL_RANGES
   IS
      CURSOR C_RANGE_RECORDS
      IS
         SELECT ROWID AS RID,
                LENGTH (FROM_SERIAL_NUMBER) SERIAL_LENGTH,
                FROM_SERIAL_NUMBER,
                TO_SERIAL_NUMBER
           FROM XXINV_SERIAL_TRACKING_BATCHES
          WHERE TO_SERIAL_NUMBER IS NOT NULL;

      V_FROM_SERIAL_NUM   NUMBER := 0;
      V_TO_SERIAL_NUM     NUMBER := 0;
      V_FROM_SERIAL_STR   VARCHAR2 (255) := NULL;
      V_TO_SERIAL_STR     VARCHAR2 (255) := NULL;
   BEGIN
      FOR I IN C_RANGE_RECORDS
      LOOP
         V_FROM_SERIAL_STR := UPPER (TRIM (I.FROM_SERIAL_NUMBER));
         V_TO_SERIAL_STR := UPPER (TRIM (I.TO_SERIAL_NUMBER));

         /* fork on serial content type (Numeric only or Alphanumeric)*/
         IF     REGEXP_REPLACE (V_FROM_SERIAL_STR, '[0-9]', '') IS NULL
            AND REGEXP_REPLACE (V_TO_SERIAL_STR, '[0-9]', '') IS NULL
         THEN                              /*Numeric: use Base-10 increments*/
            /* normalize ordering */
            IF V_FROM_SERIAL_STR > V_TO_SERIAL_STR
            THEN
               DECLARE
                  T_STR   VARCHAR2 (255);
               BEGIN
                  T_STR := V_FROM_SERIAL_STR;
                  V_FROM_SERIAL_STR := V_TO_SERIAL_STR;
                  V_TO_SERIAL_STR := T_STR;
               END;
            END IF;

            INSERT /*+ NOAPPEND IGNORE_ROW_ON_DUPKEY_INDEX(STB XXINV_SERIAL_TRACKING_U01) */
                  INTO  XXINV_SERIAL_TRACKING_BATCHES STB (
                           FROM_SERIAL_NUMBER)
               WITH SEQ (N)
                    AS (SELECT TO_NUMBER (V_FROM_SERIAL_STR) FROM DUAL
                        UNION ALL
                        SELECT N + 1
                          FROM SEQ
                         WHERE N < V_TO_SERIAL_STR)
               SELECT N
                 FROM SEQ;
         ELSE                         /*Alphanumeric: use Base-36 increments*/
            V_FROM_SERIAL_NUM := B36_TO_DEC (V_FROM_SERIAL_STR);
            V_TO_SERIAL_NUM := B36_TO_DEC (V_TO_SERIAL_STR);

            /* normalize ordering */
            IF V_FROM_SERIAL_NUM > V_TO_SERIAL_NUM
            THEN
               DECLARE
                  T_NUM   NUMBER;
                  T_STR   VARCHAR2 (255);
               BEGIN
                  T_NUM := V_FROM_SERIAL_NUM;
                  V_FROM_SERIAL_NUM := V_TO_SERIAL_NUM;
                  V_TO_SERIAL_NUM := T_NUM;
                  T_STR := V_FROM_SERIAL_STR;
                  V_FROM_SERIAL_STR := V_TO_SERIAL_STR;
                  V_TO_SERIAL_STR := T_STR;
               END;
            END IF;

            INSERT /*+ NOAPPEND IGNORE_ROW_ON_DUPKEY_INDEX(STB XXINV_SERIAL_TRACKING_U01) */
                  INTO  XXINV_SERIAL_TRACKING_BATCHES STB (
                           FROM_SERIAL_NUMBER)
               WITH SEQ (N)
                    AS (SELECT V_FROM_SERIAL_NUM FROM DUAL
                        UNION ALL
                        SELECT N + 1
                          FROM SEQ
                         WHERE N < V_TO_SERIAL_NUM)
               SELECT DEC_TO_B36 (N, I.SERIAL_LENGTH)
                 FROM SEQ;
         END IF;

         UPDATE XXINV_SERIAL_TRACKING_BATCHES
            SET TO_SERIAL_NUMBER = NULL
          WHERE ROWID = I.RID;

         COMMIT;
      END LOOP;
   END EXPAND_SERIAL_RANGES;

   PROCEDURE GENERATE_TRACKING_EXPORT_FILE (P_USER IN VARCHAR2)
   IS
      V_EXPORT_ID   NUMBER := 0;
      V_STATEMENT   VARCHAR2 (32000) := NULL;
      V_CTX         APEX_EXEC.T_CONTEXT;
      V_EXPORT      APEX_DATA_EXPORT.T_EXPORT;
      V_FILE_NAME   VARCHAR2 (255);
      V_APP_ID      NUMBER := 0;
   BEGIN
      XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE',
                  'Initialize the export record');

      /*Initialize the export record*/
      INSERT INTO XXINV_SERIAL_TRACKING_EXPORTS (EXPORT_FILE_NAME,
                                                 MIME_TYPE,
                                                 FILE_CONTENT,
                                                 EXPORTED_DATE,
                                                 EXPORTED_BY)
           VALUES ('Generating the export file',
                   NULL,
                   NULL,
                   SYSDATE,
                   P_USER)
        RETURNING EXPORT_ID
             INTO V_EXPORT_ID;

      XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE',
                  'delete records with no FROM_SERIAL_NUMBER value');

      /*trim extra spaces*/
      UPDATE XXINV_SERIAL_TRACKING_BATCHES
         SET FROM_SERIAL_NUMBER =
                UPPER (REPLACE (TRIM (FROM_SERIAL_NUMBER), '   ', '')),
             TO_SERIAL_NUMBER =
                UPPER (REPLACE (TRIM (TO_SERIAL_NUMBER), '   ', ''));

      COMMIT;

      /*delete records with no FROM_SERIAL_NUMBER value*/
      DELETE FROM XXINV_SERIAL_TRACKING_BATCHES
            WHERE FROM_SERIAL_NUMBER IS NULL;

      COMMIT;

      XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'EXPAND_SERIAL_RANGES');
      /*Expand Serial Ranges*/
      EXPAND_SERIAL_RANGES;
      XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'prepare the query');
      /*prepare the query, generate the excel file, store it in the exports table*/
      V_STATEMENT :=
         'SELECT /*+ PARALLEL */
      STB.FROM_SERIAL_NUMBER SERIAL_NUMBER,
       NVL (ISN.OLD_ITEM_CODE, ''Serial Not Found'') OLD_ITEM_CODE,
       ISN.NEW_ITEM_CODE,
       ISN.ITEM_NAME,
       ISN.ITEM_DESCRIPTION,
       ISN.ITEM_TYPE,
       ISN.ITEM_SUB_TYPE,
       ISN.CURRENT_STATUS,
       ISN.LOT_NUMBER,
       ISN.LAST_UPDATE_DATE,
       ISN.CURRENT_SUBINVENTORY_CODE,
       ISN.SHOP_ID,
       ISN.ORG_NAME,
       ISN.ORGANIZATION_CODE,
       ISN.TYPE
  FROM XXINV_SERIAL_TRACKING_BATCHES STB, XXSC_INV_SERIAL_NUMBERS ISN
 WHERE UPPER(STB.FROM_SERIAL_NUMBER) = UPPER(ISN.SERIAL_NUMBER(+))';
      XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'initialize APEX session');

      BEGIN
         SELECT APPLICATION_ID
           INTO V_APP_ID
           FROM APEX_APPLICATIONS
          WHERE APPLICATION_NAME = 'Inventory Serials';
      EXCEPTION
         WHEN OTHERS
         THEN
            V_APP_ID := 0;
      END;

      IF V_APP_ID <> 0
      THEN
         APEX_SESSION.CREATE_SESSION (P_APP_ID     => V_APP_ID,
                                      P_PAGE_ID    => 1,
                                      P_USERNAME   => P_USER);
         XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'OPEN_QUERY_CONTEXT');
         V_CTX :=
            APEX_EXEC.OPEN_QUERY_CONTEXT (
               P_LOCATION    => APEX_EXEC.C_LOCATION_LOCAL_DB,
               P_SQL_QUERY   => V_STATEMENT);
         V_FILE_NAME :=
               'Serial_Tracking_Export_'
            || TO_CHAR (SYSDATE, 'YYYYMMDD_HH24MISS')
            || '.xlsx';
         XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'EXPORT');
         V_EXPORT :=
            APEX_DATA_EXPORT.EXPORT (
               P_CONTEXT     => V_CTX,
               P_FORMAT      => APEX_DATA_EXPORT.C_FORMAT_XLSX,
               P_FILE_NAME   => V_FILE_NAME);
         XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE',
                     'UPDATE XXINV_SERIAL_TRACKING_EXPORTS');

         UPDATE XXINV_SERIAL_TRACKING_EXPORTS
            SET EXPORT_FILE_NAME = V_EXPORT.FILE_NAME,
                MIME_TYPE = V_EXPORT.MIME_TYPE,
                FILE_CONTENT = V_EXPORT.CONTENT_BLOB,
                FINISHED_DATE = SYSDATE
          WHERE EXPORT_ID = V_EXPORT_ID;

         COMMIT;
         XXIP_DEBUG ('GENERATE_TRACKING_EXPORT_FILE', 'Cleanup');
         /* Cleanup */
         APEX_EXEC.CLOSE (V_CTX);
         APEX_SESSION.DELETE_SESSION;

         COMMIT;
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         XXIP_DEBUG (
            'GENERATE_TRACKING_EXPORT_FILE',
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_STACK);

         BEGIN
            APEX_EXEC.CLOSE (V_CTX);
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;

         BEGIN
            APEX_SESSION.DELETE_SESSION;
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;
   END GENERATE_TRACKING_EXPORT_FILE;
END XXINV_SERIALS_UTILS_PKG;
/
