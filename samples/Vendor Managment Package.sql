CREATE OR REPLACE PACKAGE APPS.XXVM_THIQAH_PKG
AS
   PROCEDURE REFRESH_ERP_VENDORS;

   PROCEDURE CREATE_SYNC_REQUEST (
      P_REQUESTED_BY   IN     VARCHAR2,
      COMMENTS         IN     VARCHAR2 DEFAULT NULL,
      P_STATUS            OUT VARCHAR2,
      P_REQUEST_ID        OUT NUMBER);

   PROCEDURE ADD_SYNC_SELECTION_CRITERIA (
      P_REQUEST_ID          IN     NUMBER,
      P_SQL_CONDITION       IN     VARCHAR2,
      P_DISPLAY_CONDITION   IN     VARCHAR2,
      P_USER                IN     VARCHAR2,
      P_STATUS                 OUT VARCHAR2);

   PROCEDURE DELETE_SYNC_REQUEST (P_REQUEST_ID IN NUMBER);

   PROCEDURE SELECT_VENDORS_FOR_SYNC (P_REQUEST_ID   IN     NUMBER,
                                      P_USER         IN     VARCHAR2,
                                      P_STATUS          OUT VARCHAR2);

   PROCEDURE SUBMIT_SYNC_REQEUST_FOR_APPROVAL (
      P_TEST_RUN_INSTANCE_ID   IN     NUMBER,
      P_REQUEST_ID             IN     NUMBER,
      P_USER                   IN     VARCHAR2,
      P_STATUS                    OUT VARCHAR2);

   PROCEDURE EXECUTE_SYNC_REQUEST (P_REQUEST_ID IN NUMBER);

   PROCEDURE FETCH_CR_FROM_THIQAH (P_CR_NUMBER   IN     VARCHAR2,
                                   P_STATUS         OUT VARCHAR2);

   PROCEDURE UPDATE_ERP_VENDORS (P_REQUEST_ID IN NUMBER);

   FUNCTION TO_BOOL_FLAG (P_VAL VARCHAR2)
      RETURN VARCHAR2;

   FUNCTION GET_CR_EXPIRY_DATE (P_VENDOR_ID NUMBER)
      RETURN DATE;
END XXVM_THIQAH_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXVM_THIQAH_PKG
AS
   PROCEDURE REFRESH_ERP_VENDORS
   IS
      V_QUERY         CLOB := NULL;
      V_ERROR_MSG     VARCHAR2 (32767) := NULL;
      V_CLOB_OUTPUT   CLOB;
      V_BLOB_OUTPUT   BLOB;
   BEGIN
      V_QUERY :=
         'SELECT DISTINCT
       PV.VENDOR_ID,
       PV.SEGMENT1 VENDOR_NUMBER,
       PV.VENDOR_NAME || '' - '' || NVL (PS.ATTRIBUTE2, PV.VENDOR_NAME_ALT)
          VENDOR_NAME,
       TRIM (PSI.INCOME_TAX_ID) CR_NUMBER,
       (SELECT TO_CHAR (PBC.EXPIRATION_DATE, ''DD/MM/YYYY'')
          FROM POZ_BUS_CLASSIFICATIONS PBC
         WHERE     PBC.CERTIFYING_AGENCY_ID = ''1003''
               AND PBC.VENDOR_ID = PS.VENDOR_ID
               AND ROWNUM = 1)
          CR_EXPIRY_DATE,
       TO_CHAR (PV.CREATION_DATE, ''DD/MM/YYYY'') CREATION_DATE,
       TO_CHAR (PV.LAST_UPDATE_DATE, ''DD/MM/YYYY'') LAST_UPDATE_DATE,
       DECODE (
          NVL (
             (SELECT COUNT (SEGMENT1)
                FROM PO_HEADERS_ALL PHA
               WHERE     PHA.VENDOR_ID = PS.VENDOR_ID
                     AND PHA.TYPE_LOOKUP_CODE = ''STANDARD''
                     AND PHA.DOCUMENT_STATUS = ''OPEN''),
             0),
          0, ''N'',
          ''Y'')
          OPEN_PO_FLAG,
       DECODE (
          NVL (
             (SELECT COUNT (AP.INVOICE_NUM)
                FROM AP_INVOICES_ALL AP
               WHERE     AP.VENDOR_ID = PS.VENDOR_ID
                     AND AP.APPROVAL_STATUS NOT IN (''CANCELLED'', ''FULL'')
                     AND AP.INVOICE_AMOUNT <> NVL (AP.AMOUNT_PAID, 0)),
             0),
          0, ''N'',
          ''Y'')
          AS OPEN_INVOICE_FLAG,
       PV.VENDOR_TYPE_LOOKUP_CODE VENDOR_TYPE,
       ( (SELECT CLASSIFICATION_ID
            FROM POZ_BUS_CLASSIFICATIONS PBC
           WHERE     PBC.CERTIFYING_AGENCY_ID = ''1003''
                 AND PBC.VENDOR_ID = PV.VENDOR_ID
                 AND OBJECT_VERSION_NUMBER =
                        (SELECT MAX (OBJECT_VERSION_NUMBER)
                           FROM POZ_BUS_CLASSIFICATIONS
                          WHERE     VENDOR_ID = PBC.VENDOR_ID
                                AND CERTIFYING_AGENCY_ID = ''1003'')
                 AND ROWNUM = 1))
          CLASSIFICATION_ID
  FROM POZ_SUPPLIERS PS,
       POZ_SUPPLIERS_V PV,
       POZ_SUPPLIERS_PII PSI,
       FND_TERRITORIES_TL TL,
       FUSION.FND_LOOKUP_VALUES FLV
 WHERE     PS.VENDOR_ID = PV.VENDOR_ID
       AND PV.VENDOR_ID = PSI.VENDOR_ID
       AND PSI.VENDOR_ID = PS.VENDOR_ID
       AND TL.TERRITORY_CODE = PS.TAXPAYER_COUNTRY
       AND PV.VENDOR_TYPE_LOOKUP_CODE = FLV.LOOKUP_CODE
       AND FLV.LOOKUP_TYPE = ''POZ_VENDOR_TYPE''
       AND FLV.LANGUAGE = ''US''
       AND FLV.ENABLED_FLAG = ''Y''
       AND FLV.TAG = ''Y''
       AND TL.LANGUAGE = ''US''
       AND UPPER (TL.TERRITORY_SHORT_NAME) = ''SAUDI ARABIA''
       AND SUBSTR (TRIM (PSI.INCOME_TAX_ID), 1, 1) = ''7''
       AND LENGTH (TRIM (PSI.INCOME_TAX_ID)) = 10';

      APPS.XXFDH_UTILITIES_DIRECT_PKG.RUN_QUERY (P_QUERY     => V_QUERY,
                                                 P_RESULTS   => V_CLOB_OUTPUT,
                                                 P_STATUS    => V_ERROR_MSG);

      IF V_CLOB_OUTPUT IS NOT NULL
      THEN
         V_BLOB_OUTPUT :=
            APEX_UTIL.CLOB_TO_BLOB (P_CLOB      => V_CLOB_OUTPUT,
                                    P_CHARSET   => 'AL32UTF8');

         EXECUTE IMMEDIATE 'TRUNCATE TABLE XXVM_ERP_VENDORS_TEMP';

         INSERT INTO XXVM_ERP_VENDORS_TEMP (VENDOR_ID,
                                            VENDOR_NUMBER,
                                            VENDOR_NAME,
                                            CR_NUMBER,
                                            CR_EXPIRY_DATE,
                                            CREATION_DATE,
                                            LAST_UPDATED_DATE,
                                            OPEN_PO_FLAG,
                                            OPEN_INVOICE_FLAG,
                                            VENDOR_TYPE,
                                            CLASSIFICATION_ID)
            SELECT COL001 VENDOR_ID,
                   COL002 VENDOR_NUMBER,
                   COL003 VENDOR_NAME,
                   COL004 CR_NUMBER,
                   TO_DATE (COL005, 'DD/MM/RRRR') CR_EXPIRY_DATE,
                   TO_DATE (COL006, 'DD/MM/RRRR') CREATION_DATE,
                   TO_DATE (COL007, 'DD/MM/RRRR') LAST_UPDATED_DATE,
                   COL008 OPEN_PO_FLAG,
                   COL009 OPEN_INVOICE_FLAG,
                   COL010 VENDOR_TYPE,
                   COL011 CLASSIFICATION_ID
              FROM TABLE (
                      APEX_DATA_PARSER.PARSE (P_CONTENT     => V_BLOB_OUTPUT,
                                              P_FILE_TYPE   => 2,
                                              P_NULLIF      => 'null'))
             WHERE LINE_NUMBER > 1;

         COMMIT;

         MERGE INTO XXVM_ERP_VENDORS EV
              USING (SELECT * FROM XXVM_ERP_VENDORS_TEMP) EV2
                 ON (EV.VENDOR_ID = EV2.VENDOR_ID)
         WHEN MATCHED
         THEN
            UPDATE SET EV.VENDOR_NUMBER = EV2.VENDOR_NUMBER,
                       EV.VENDOR_NAME = EV2.VENDOR_NAME,
                       EV.CR_NUMBER = EV2.CR_NUMBER,
                       EV.CR_EXPIRY_DATE = EV2.CR_EXPIRY_DATE,
                       EV.CREATION_DATE = EV2.CREATION_DATE,
                       EV.LAST_UPDATED_DATE = EV2.LAST_UPDATED_DATE,
                       EV.OPEN_PO_FLAG = EV2.OPEN_PO_FLAG,
                       EV.OPEN_INVOICE_FLAG = EV2.OPEN_INVOICE_FLAG,
                       EV.VENDOR_TYPE = EV2.VENDOR_TYPE,
                       EV.CLASSIFICATION_ID = EV2.CLASSIFICATION_ID
         WHEN NOT MATCHED
         THEN
            INSERT     (EV.VENDOR_ID,
                        EV.VENDOR_NUMBER,
                        EV.VENDOR_NAME,
                        EV.CR_NUMBER,
                        EV.CR_EXPIRY_DATE,
                        EV.CREATION_DATE,
                        EV.LAST_UPDATED_DATE,
                        EV.OPEN_PO_FLAG,
                        EV.OPEN_INVOICE_FLAG,
                        EV.VENDOR_TYPE,
                        EV.CLASSIFICATION_ID)
                VALUES (EV2.VENDOR_ID,
                        EV2.VENDOR_NUMBER,
                        EV2.VENDOR_NAME,
                        EV2.CR_NUMBER,
                        EV2.CR_EXPIRY_DATE,
                        EV2.CREATION_DATE,
                        EV2.LAST_UPDATED_DATE,
                        EV2.OPEN_PO_FLAG,
                        EV2.OPEN_INVOICE_FLAG,
                        EV2.VENDOR_TYPE,
                        EV2.CLASSIFICATION_ID);

         COMMIT;
      END IF;
   END REFRESH_ERP_VENDORS;

   PROCEDURE CREATE_SYNC_REQUEST (
      P_REQUESTED_BY   IN     VARCHAR2,
      COMMENTS         IN     VARCHAR2 DEFAULT NULL,
      P_STATUS            OUT VARCHAR2,
      P_REQUEST_ID        OUT NUMBER)
   IS
      V_APPROVAL_STATUS   VARCHAR2 (255) := NULL;
      V_APPROVAL_DATE     DATE := NULL;
   BEGIN
      V_APPROVAL_STATUS :=
         CASE
            WHEN UPPER (P_REQUESTED_BY) = 'SYSTEM AUTOMATIONS'
            THEN
               'Not Required'
            ELSE
               'Required'
         END;
      V_APPROVAL_DATE :=
         CASE
            WHEN UPPER (P_REQUESTED_BY) = 'SYSTEM' THEN SYSDATE
            ELSE NULL
         END;

      INSERT INTO XXVM_SYNC_REQUESTS (REQUESTED_BY,
                                      REQUESTED_DATE,
                                      APPROVAL_STATUS,
                                      APPROVAL_DATE,
                                      APPROVAL_INSTANCE_ID,
                                      COMMENTS)
           VALUES (P_REQUESTED_BY,
                   SYSDATE,
                   V_APPROVAL_STATUS,
                   V_APPROVAL_DATE,
                   NULL,
                   COMMENTS)
        RETURNING REQUEST_ID
             INTO P_REQUEST_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END CREATE_SYNC_REQUEST;

   PROCEDURE ADD_SYNC_SELECTION_CRITERIA (
      P_REQUEST_ID          IN     NUMBER,
      P_SQL_CONDITION       IN     VARCHAR2,
      P_DISPLAY_CONDITION   IN     VARCHAR2,
      P_USER                IN     VARCHAR2,
      P_STATUS                 OUT VARCHAR2)
   IS
   BEGIN
      BEGIN
         DELETE FROM XXVM_SYNC_SELECTION_CRITERIA
               WHERE REQUEST_ID = P_REQUEST_ID;

         COMMIT;
      EXCEPTION
         WHEN OTHERS
         THEN
            NULL;
      END;

      INSERT
        INTO XXVM_SYNC_SELECTION_CRITERIA (REQUEST_ID,
                                           SQL_CONDITION,
                                           DISPLAY_CONDITION)
      VALUES (P_REQUEST_ID, P_SQL_CONDITION, P_DISPLAY_CONDITION);

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END ADD_SYNC_SELECTION_CRITERIA;

   PROCEDURE DELETE_SYNC_REQUEST (P_REQUEST_ID IN NUMBER)
   IS
   BEGIN
      NULL;
   END DELETE_SYNC_REQUEST;

   PROCEDURE SELECT_VENDORS_FOR_SYNC (P_REQUEST_ID   IN     NUMBER,
                                      P_USER         IN     VARCHAR2,
                                      P_STATUS          OUT VARCHAR2)
   IS
      V_SQL_CODITION   VARCHAR2 (4000) := NULL;
      V_STATEMENT      VARCHAR2 (32000) := NULL;
   BEGIN
      BEGIN
         SELECT SQL_CONDITION
           INTO V_SQL_CODITION
           FROM XXVM_SYNC_SELECTION_CRITERIA
          WHERE REQUEST_ID = P_REQUEST_ID;
      EXCEPTION
         WHEN OTHERS
         THEN
            V_SQL_CODITION := NULL;
      END;

      IF V_SQL_CODITION IS NOT NULL
      THEN
         V_STATEMENT :=
               'INSERT INTO XXVM_SYNC_SELECTED_VENDORS (REQUEST_ID, VENDOR_ID) SELECT '
            || P_REQUEST_ID
            || ', VENDOR_ID FROM XXVM_ERP_VENDORS WHERE '
            || V_SQL_CODITION;

         EXECUTE IMMEDIATE V_STATEMENT;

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
   END SELECT_VENDORS_FOR_SYNC;

   PROCEDURE SUBMIT_SYNC_REQEUST_FOR_APPROVAL (
      P_TEST_RUN_INSTANCE_ID   IN     NUMBER,
      P_REQUEST_ID             IN     NUMBER,
      P_USER                   IN     VARCHAR2,
      P_STATUS                    OUT VARCHAR2)
   IS
      V_IN_PROGRESS_REQUESTS   VARCHAR2 (1) := 'N';
      V_INSTANCE_ID            NUMBER := 0;
      V_STATUS                 VARCHAR2 (32000) := NULL;
   BEGIN
      BEGIN
         SELECT 'Y'
           INTO V_IN_PROGRESS_REQUESTS
           FROM XXVM_SYNC_REQUESTS
          WHERE     UPPER (NVL (APPROVAL_STATUS, 'REQUIRED')) IN ('IN PROGRESS')
                AND ROWNUM = 1;
      EXCEPTION
         WHEN OTHERS
         THEN
            V_IN_PROGRESS_REQUESTS := 'N';
      END;

      IF NVL (V_IN_PROGRESS_REQUESTS, 'N') = 'N'
      THEN
         BEGIN
            DELETE FROM APPS.XXIP_WF_PERFORMER_ACTIONS_T
                  WHERE INSTANCE_ID = P_TEST_RUN_INSTANCE_ID;

            DELETE FROM APPS.XXIP_WF_INSTANCE_ACTIONS_T
                  WHERE INSTANCE_ID = P_TEST_RUN_INSTANCE_ID;

            DELETE FROM APPS.XXIP_WF_INSTANCE_RULES_T
                  WHERE INSTANCE_ID = P_TEST_RUN_INSTANCE_ID;

            DELETE FROM APPS.XXIP_WF_INSTANCE_ATTRIB_VALS_T
                  WHERE INSTANCE_ID = P_TEST_RUN_INSTANCE_ID;

            DELETE FROM APPS.XXIP_WF_ENTITY_INSTANCES_T
                  WHERE INSTANCE_ID = P_TEST_RUN_INSTANCE_ID;

            COMMIT;
         EXCEPTION
            WHEN OTHERS
            THEN
               NULL;
         END;

         APPS.XXIP_WF_ENGINE_RUNTIME_PKG.INITIATE_APPROVAL_INSTANCE (
            P_ENTITY_NAME   => 'Thiqah Sync Request',
            P_PK1_VALUE     => P_REQUEST_ID,
            P_USER          => P_USER,
            P_INSTANCE_ID   => V_INSTANCE_ID,
            P_STATUS        => V_STATUS);
         COMMIT;
         P_STATUS := 'SUCCESS';
      ELSIF NVL (V_IN_PROGRESS_REQUESTS, 'N') = 'Y'
      THEN
         P_STATUS :=
            'You cannot submit a new request while other requests are in progress ';
      END IF;
   END SUBMIT_SYNC_REQEUST_FOR_APPROVAL;

   PROCEDURE EXECUTE_SYNC_REQUEST (P_REQUEST_ID IN NUMBER)
   IS
      CURSOR C_SELECTED_VENDORS
      IS
         SELECT VEV.RECORD_ID, VEV.CR_NUMBER, SEV.SELECTION_ID
           FROM XXVM_SYNC_SELECTED_VENDORS SEV, XXVM_ERP_VENDORS VEV
          WHERE     SEV.VENDOR_ID = VEV.VENDOR_ID
                AND SEV.REQUEST_ID = P_REQUEST_ID
                AND NVL (UPPER (SEV.EXECUTION_STATUS), 'X') <> 'SUCCESS';

      V_STATUS   VARCHAR2 (4000) := NULL;
   BEGIN
      FOR I IN C_SELECTED_VENDORS
      LOOP
         FETCH_CR_FROM_THIQAH (P_CR_NUMBER   => I.CR_NUMBER,
                               P_STATUS      => V_STATUS);

         UPDATE XXVM_SYNC_SELECTED_VENDORS SEV
            SET SEV.EXECUTION_DATE = SYSDATE, SEV.EXECUTION_STATUS = V_STATUS
          WHERE SELECTION_ID = I.SELECTION_ID;

         COMMIT;

         UPDATE XXVM_ERP_VENDORS VEV
            SET VEV.THIQAH_SYNC_DATE = SYSDATE,
                VEV.THIQAH_SYNC_STATUS = V_STATUS
          WHERE RECORD_ID = I.RECORD_ID;

         COMMIT;
      END LOOP;

      UPDATE_ERP_VENDORS (P_REQUEST_ID => P_REQUEST_ID);
   END EXECUTE_SYNC_REQUEST;

   PROCEDURE FETCH_CR_FROM_THIQAH (P_CR_NUMBER   IN     VARCHAR2,
                                   P_STATUS         OUT VARCHAR2)
   IS
      V_VENDOR_RECORD_ID    NUMBER := 0;
      V_APP_ID              NUMBER := 0;
      V_API_KEY             VARCHAR2 (1000) := NULL;
      V_URL                 VARCHAR2 (255) := NULL;
      V_BASE_URL            VARCHAR2 (255)
         :=    'https://api.wathq.sa/commercial-registration/fullinfo/'
            || P_CR_NUMBER
            || '?language=';
      V_RESP                CLOB;
      V_LANGUAGE            VARCHAR2 (2) := NULL;
      V_CR_NATIONAL_NO      VARCHAR2 (255);
      V_CR_NO               VARCHAR2 (255);
      V_CR_RECORD_ID        NUMBER;
      V_CAPITAL_RECORD_ID   NUMBER;
      V_STATUS_CODE         PLS_INTEGER;
      V_HEADERS             APEX_WEB_SERVICE.HEADER_TABLE;
   BEGIN
      BEGIN
         SELECT RECORD_ID
           INTO V_VENDOR_RECORD_ID
           FROM XXVM_ERP_VENDORS
          WHERE CR_NUMBER = P_CR_NUMBER AND ROWNUM = 1;
      EXCEPTION
         WHEN OTHERS
         THEN
            V_VENDOR_RECORD_ID := 0;
      END;

      IF V_VENDOR_RECORD_ID <> 0
      THEN
         SELECT APPLICATION_ID
           INTO V_APP_ID
           FROM APEX_APPLICATIONS
          WHERE ALIAS = 'VENDOR-MANAGEMENT' AND ROWNUM = 1;

         APEX_SESSION.CREATE_SESSION (P_APP_ID     => V_APP_ID,
                                      P_PAGE_ID    => 1,
                                      P_USERNAME   => 'APEX_BACKGROUND');
         V_API_KEY := APEX_APP_SETTING.GET_VALUE (P_NAME => 'APIKEY');
         APEX_SESSION.DELETE_SESSION;

         FOR I IN 1 .. 2
         LOOP
            V_LANGUAGE := CASE WHEN I = 1 THEN 'ar' ELSE 'en' END;
            V_URL := V_BASE_URL || V_LANGUAGE;
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (1).NAME := 'accept';
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (1).VALUE := 'application/json';
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (2).NAME := 'apiKey';
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (2).VALUE := V_API_KEY;

            BEGIN
               V_RESP :=
                  APEX_WEB_SERVICE.MAKE_REST_REQUEST (
                     P_URL                => V_URL,
                     P_HTTP_METHOD        => 'GET',
                     P_WALLET_PATH        => XXIP_UTILS.FUSION_WALLET_PATH,
                     P_TRANSFER_TIMEOUT   => 600);
            EXCEPTION
               WHEN OTHERS
               THEN
                  NULL;
            END;

            INSERT INTO XXFDH_DP_REQUEST_LOG LL (LL.SERVICE_URL,
                                                 LL.RESPONSE_CONTENT,
                                                 LL.CREATION_DATE,
                                                 LL.MESSAGE_ID,
                                                 LL.DP_SYSTEM,
                                                 LL.EXTERNAL_MESSAGE_ID)
                 VALUES (V_URL,
                         V_RESP,
                         SYSDATE,
                         'FDH_' || TO_CHAR (XXFDH_DP_MSG_SEQ.NEXTVAL),
                         'WATHQ',
                         P_CR_NUMBER);

            COMMIT;

            V_CR_NATIONAL_NO := JSON_VALUE (V_RESP, '$.crNationalNumber' RETURNING VARCHAR2);
             V_CR_NO          := JSON_VALUE(V_RESP, '$.crNumber' RETURNING VARCHAR2);

             IF V_CR_NATIONAL_NO IS NULL AND V_CR_NO IS NULL THEN
             V_STATUS_CODE := APEX_WEB_SERVICE.G_STATUS_CODE;
             IF V_STATUS_CODE = 500 THEN
             V_HEADERS := APEX_WEB_SERVICE.G_HEADERS;
             FOR X IN 1 .. V_HEADERS.COUNT LOOP
             IF V_HEADERS(X).NAME = 'THIQAH-API-Reason' THEN
             P_STATUS := 'Unrecognized API response: '||V_HEADERS(X).VALUE;
             END IF;
    END LOOP;
    ELSE
             P_STATUS := 'Unrecognized API response: '||V_RESP;
             END IF;
             ELSE
             /*delete existing sync records*/
             FOR R IN (SELECT RECORD_ID
                     FROM XXVM_CR_HEADERS
                    WHERE VENDOR_RECORD_ID = V_VENDOR_RECORD_ID
                    AND CR_LANGUAGE = V_LANGUAGE)
         LOOP
            DELETE FROM XXVM_CR_ACTIVITIES
                  WHERE CR_RECORD_ID = R.RECORD_ID;

            DELETE FROM XXVM_CR_MANAGEMENT
                  WHERE CR_RECORD_ID = R.RECORD_ID;

            DELETE FROM XXVM_CR_PARTIES
                  WHERE CR_RECORD_ID = R.RECORD_ID;

            FOR C IN (SELECT RECORD_ID
                        FROM XXVM_CR_CAPTIAL
                       WHERE CR_RECORD_ID = R.RECORD_ID)
            LOOP
               DELETE FROM XXVM_CR_CAPITAL_STOCKS
                     WHERE CAPITAL_RECORD_ID = C.RECORD_ID;
            END LOOP;

            DELETE FROM XXVM_CR_CAPTIAL
                  WHERE CR_RECORD_ID = R.RECORD_ID;

            DELETE FROM XXVM_CR_HEADERS
                  WHERE RECORD_ID = R.RECORD_ID;
         END LOOP;

         /*Insert CR Header returning CR_RECORD_ID*/
         INSERT INTO XXVM_CR_HEADERS (
                VENDOR_RECORD_ID,
                CR_NATIONAL_NUMBER,
                CR_NUMBER,
                VERSION_NUMBER,
                CR_LANGUAGE,
                VENDOR_NAME,
                CR_CAPITAL,
                COMPANY_DURATION,
                IS_MAIN,
                CR_ISSUE_DATE_GREGORIAN,
                CR_ISSUE_DATE_HIJRI,
                MAIN_CR_NATIONAL_NUMBER,
                MAIN_CR_NUMBER,
                IS_IN_LIQUIDATION_PROCESS,
                HAS_ECOMMERCE,
                HEADQUARTER_CITY_NAME,
                IS_LICENSE_BASED,
                LICENSE_ISSUER_NATIONAL_NUMBER,
                LICENSE_ISSUER_NAME,
                PARTNERS_NATIONALITY,
                ENTITY_TYPE_NAME,
                ENTITY_TYPE_FORM_NAME,
                STATUS_NAME,
                CONFIRMATION_DATE_GREGORIAN,
                CONFIRMATION_DATE_HIJRI,
                SUSPENSION_DATE_GREGORIAN,
                SUSPENSION_DATE_HIJRI,
                REACTIVATION_DATE_GREGORIAN,
                REACTIVATION_DATE_HIJRI,
                DELETION_DATE_GREGORIAN,
                DELETION_DATE_HIJRI,
                CONTACT_PHONE_NUMBER,
                CONTACT_MOBILE_NUMBER,
                CONTACT_EMAIL_ADDRESS,
                CONTACT_WEB_URL,
                IS_FIRST_FISCAL_YEAR,
                CALENDAR_TYPE,
                FISCAL_YEAR_END_MONTH,
                FISCAL_YEAR_END_DAY,
                FISCAL_YEAR_END_YEAR
             )
             VALUES (
                V_VENDOR_RECORD_ID,
                V_CR_NATIONAL_NO,
                V_CR_NO,
                JSON_VALUE(V_RESP, '$.versionNo' RETURNING NUMBER),
                V_LANGUAGE,
                JSON_VALUE(V_RESP, '$.name' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.crCapital' RETURNING NUMBER),
                JSON_VALUE(V_RESP, '$.companyDuration' RETURNING NUMBER),
                TO_BOOL_FLAG(JSON_VALUE(V_RESP, '$.isMain' RETURNING VARCHAR2)),
                CASE
                   WHEN JSON_VALUE(V_RESP, '$.issueDateGregorian' RETURNING VARCHAR2) IS NOT NULL
                   THEN TO_DATE(JSON_VALUE(V_RESP, '$.issueDateGregorian' RETURNING VARCHAR2), 'YYYY-MM-DD')
                END,
                JSON_VALUE(V_RESP, '$.issueDateHijri' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.mainCrNationalNumber' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.mainCrNumber' RETURNING VARCHAR2),
                TO_BOOL_FLAG(JSON_VALUE(V_RESP, '$.inLiquidationProcess' RETURNING VARCHAR2)),
                TO_BOOL_FLAG(JSON_VALUE(V_RESP, '$.hasEcommerce' RETURNING VARCHAR2)),
                JSON_VALUE(V_RESP, '$.headquarterCityName' RETURNING VARCHAR2),
                TO_BOOL_FLAG(JSON_VALUE(V_RESP, '$.isLicenseBased' RETURNING VARCHAR2)),
                JSON_VALUE(V_RESP, '$.licenseIssuerNationalNumber' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.licenseIssuerName' RETURNING VARCHAR2),
                COALESCE(
                   JSON_VALUE(V_RESP, '$.PartnersNationalityName' RETURNING VARCHAR2),
                   JSON_VALUE(V_RESP, '$.partnersNationalityName' RETURNING VARCHAR2)
                ),
                JSON_VALUE(V_RESP, '$.entityType.name' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.entityType.formName' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.status.name' RETURNING VARCHAR2),
                CASE
                   WHEN JSON_VALUE(V_RESP, '$.status.confirmationDate.gregorian' RETURNING VARCHAR2) IS NOT NULL
                   THEN TO_DATE(JSON_VALUE(V_RESP, '$.status.confirmationDate.gregorian' RETURNING VARCHAR2), 'YYYY-MM-DD')
                END,
                JSON_VALUE(V_RESP, '$.status.confirmationDate.hijri' RETURNING VARCHAR2),
                CASE
                   WHEN JSON_VALUE(V_RESP, '$.status.suspensionDate.gregorian' RETURNING VARCHAR2) IS NOT NULL
                   THEN TO_DATE(JSON_VALUE(V_RESP, '$.status.suspensionDate.gregorian' RETURNING VARCHAR2), 'YYYY-MM-DD')
                END,
                JSON_VALUE(V_RESP, '$.status.suspensionDate.hijri' RETURNING VARCHAR2),
                CASE
                   WHEN JSON_VALUE(V_RESP, '$.status.reactivationDate.gregorian' RETURNING VARCHAR2) IS NOT NULL
                   THEN TO_DATE(JSON_VALUE(V_RESP, '$.status.reactivationDate.gregorian' RETURNING VARCHAR2), 'YYYY-MM-DD')
                END,
                JSON_VALUE(V_RESP, '$.status.reactivationDate.hijri' RETURNING VARCHAR2),
                CASE
                   WHEN JSON_VALUE(V_RESP, '$.status.deletionDate.gregorian' RETURNING VARCHAR2) IS NOT NULL
                   THEN TO_DATE(JSON_VALUE(V_RESP, '$.status.deletionDate.gregorian' RETURNING VARCHAR2), 'YYYY-MM-DD')
                END,
                JSON_VALUE(V_RESP, '$.status.deletionDate.hijri' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.contactInfo.phoneNo' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.contactInfo.mobileNo' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.contactInfo.email' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.contactInfo.websiteUrl' RETURNING VARCHAR2),
                TO_BOOL_FLAG(JSON_VALUE(V_RESP, '$.fiscalYear.isFirst' RETURNING VARCHAR2)),
                JSON_VALUE(V_RESP, '$.fiscalYear.calendarTypeName' RETURNING VARCHAR2),
                JSON_VALUE(V_RESP, '$.fiscalYear.endMonth' RETURNING NUMBER),
                JSON_VALUE(V_RESP, '$.fiscalYear.endDay' RETURNING NUMBER),
                JSON_VALUE(V_RESP, '$.fiscalYear.endYear' RETURNING NUMBER)
             )
             RETURNING RECORD_ID INTO V_CR_RECORD_ID;

             /*Insert CAPITAL returning CAPITAL_RECORD_ID*/
             IF JSON_EXISTS(V_RESP, '$.capital') THEN
                INSERT INTO XXVM_CR_CAPTIAL (
                   CR_RECORD_ID,
                   CURRENCY_NAME,
                   CONTRIBUTION_TYPE,
                   CONTRIB_CASH_CAPITAL,
                   CONTRIB_IN_KIND_CAPITAL,
                   CONTRIBUTION_VALUE,
                   TOTAL_CASH_CONTRIBUTION,
                   TOTAL_IN_KIND_CONTRIBUTION,
                   STOCK_CAPITAL_TYPE,
                   STOCK_CASH_CAPITAL,
                   STOCK_IN_KIND_CAPITAL,
                   STOCK_CAPITAL_VALUE,
                   STOCK_ANNOUNCED_CAPITAL,
                   STOCK_PAID_CAPITAL
                )
                VALUES (
                   V_CR_RECORD_ID,
                   JSON_VALUE(V_RESP, '$.capital.currencyName' RETURNING VARCHAR2),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.typeName' RETURNING VARCHAR2),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.cashCapital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.inKindCapital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.contributionValue' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.totalCashContribution' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.contributionCapital.totalInKindContribution' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.typeName' RETURNING VARCHAR2),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.cashCapital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.inKindCapital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.capital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.announcedCapital' RETURNING NUMBER),
                   JSON_VALUE(V_RESP, '$.capital.stockCapital.paidCapital' RETURNING NUMBER)
                )
                RETURNING RECORD_ID INTO V_CAPITAL_RECORD_ID;

                /*Insert CAPITAL_STOCKS (array under $.capital.stockCapital.stocks[*])*/
                IF JSON_EXISTS(V_RESP, '$.capital.stockCapital.stocks') THEN
                   INSERT INTO XXVM_CR_CAPITAL_STOCKS (
                      CAPITAL_RECORD_ID,
                      STOCK_TYPE,
                      STOCK_COUNT,
                      STOCK_VALUE,
                      CLASS_NAME
                   )
                   SELECT
                      V_CAPITAL_RECORD_ID,
                      JT.TYPENAME,
                      JT.CNT,
                      JT.VAL,
                      JT.CLASSNAME
                     FROM JSON_TABLE(
                             V_RESP,
                             '$.capital.stockCapital.stocks[*]'
                             COLUMNS (
                                TYPENAME   VARCHAR2(255)  PATH '$.typeName',
                                CNT        NUMBER         PATH '$.count',
                                VAL        NUMBER         PATH '$.value',
                                CLASSNAME  VARCHAR2(255)  PATH '$.className'
                             )
                          ) JT;
                END IF;
             END IF;

             /*Insert PARTIES (array under $.parties[*])*/
             IF JSON_EXISTS(V_RESP, '$.parties') THEN
                INSERT INTO XXVM_CR_PARTIES (
                   CR_RECORD_ID,
                   PARTY_NAME,
                   PARTY_TYPE,
                   PARTY_ID,
                   PARTY_ID_TYPE,
                   CR_NUMBER,
                   LICENSE_NO,
                   PARTY_NATIONALITY,
                   PARTNERSHIP_TYPE,
                   CASH_CONTRIBUTION_COUNT,
                   IN_KIND_CONTRIBUTION_COUNT,
                   TOTAL_CONTRIBUTION_COUNT
                )
                SELECT
                   V_CR_RECORD_ID,
                   JT.NAME,
                   JT.TYPENAME,
                   JT.IDENTITYID,
                   JT.IDENTITYTYPENAME,
                   JT.CRNUMBER,
                   JT.LICENSENO,
                   JT.NATIONALITY,
                   JT.PARTNERSHIPTYPE,
                   JT.CASHCNT,
                   JT.INKINDCNT,
                   JT.TOTALCNT
                  FROM JSON_TABLE(
                          V_RESP,
                          '$.parties[*]'
                          COLUMNS (
                             NAME              VARCHAR2(1000) PATH '$.name',
                             TYPENAME           VARCHAR2(255)  PATH '$.typeName',
                             IDENTITYID         VARCHAR2(255)  PATH '$.identity.id',
                             IDENTITYTYPENAME   VARCHAR2(255)  PATH '$.identity.typeName',
                             CRNUMBER           VARCHAR2(255)  PATH '$.crNumber',
                             LICENSENO          VARCHAR2(255)  PATH '$.licenseNo',
                             NATIONALITY        VARCHAR2(255)  PATH '$.nationality',
                             PARTNERSHIPTYPE    VARCHAR2(255)  PATH '$.partnership[0].name',
                             CASHCNT            NUMBER         PATH '$.partnerShare.cashContributionCount',
                             INKINDCNT          NUMBER         PATH '$.partnerShare.inKindContributionCount',
                             TOTALCNT           NUMBER         PATH '$.partnerShare.totalContributionCount'
                          )
                       ) JT;
             END IF;

             /*Insert MANAGEMENT (structureName + managers array)*/
             IF JSON_EXISTS(V_RESP, '$.managers') THEN
                INSERT INTO XXVM_CR_MANAGEMENT (
                   CR_RECORD_ID,
                   MANAGEMENT_STRUCTURE,
                   MANAGER_NAME,
                   MANAGER_TYPE,
                   IS_LICENSED,
                   MANAGER_ID,
                   MANAGER_ID_TYPE,
                   MANAGER_NATIONALITY,
                   POSITION_NAME
                )
                SELECT
                   V_CR_RECORD_ID,
                   JSON_VALUE(V_RESP, '$.management.structureName' RETURNING VARCHAR2),
                   JT.NAME,
                   JT.TYPENAME,
                   TO_BOOL_FLAG(JT.ISLICENSED),
                   JT.IDENTITYID,
                   JT.IDENTITYTYPENAME,
                   JT.NATIONALITYNAME,
                   JT.POSITIONNAME
                  FROM JSON_TABLE(
                          V_RESP,
                          '$.managers[*]'
                          COLUMNS (
                             NAME             VARCHAR2(1000) PATH '$.name',
                             TYPENAME          VARCHAR2(255)  PATH '$.typeName',
                             ISLICENSED        VARCHAR2(10)   PATH '$.isLicensed',
                             IDENTITYID        VARCHAR2(255)  PATH '$.identity.id',
                             IDENTITYTYPENAME  VARCHAR2(255)  PATH '$.identity.typeName',
                             NATIONALITYNAME   VARCHAR2(255)  PATH '$.nationality.name',
                             POSITIONNAME      VARCHAR2(255)  PATH '$.positions[0].name'
                          )
                       ) JT;
             END IF;

             /*Insert ACTIVITIES (array under $.activities[*])*/
             IF JSON_EXISTS(V_RESP, '$.activities') THEN
                INSERT INTO XXVM_CR_ACTIVITIES (
                   CR_RECORD_ID,
                   ACTIVITY_NAME
                )
                SELECT
                   V_CR_RECORD_ID,
                   JT.NAME
                  FROM JSON_TABLE(
                          V_RESP,
                          '$.activities[*]'
                          COLUMNS (
                             NAME VARCHAR2(1000) PATH '$.name'
                          )
                       ) JT;
             END IF;

             COMMIT;

            P_STATUS := 'SUCCESS';
             END IF;
         END LOOP;
      ELSIF V_VENDOR_RECORD_ID = 0
      THEN
         P_STATUS :=
            'The provided CR Number is not found in the current vendors data set.';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END FETCH_CR_FROM_THIQAH;


PROCEDURE UPDATE_ERP_VENDORS (P_REQUEST_ID IN NUMBER)
IS
   V_DP_URL               VARCHAR2 (1000) := XXIP_UTILS.fusion_url;
   V_SAAS_URI             VARCHAR2 (1000)
                             := '/fscmRestApi/resources/11.13.18.05/suppliers';
   p_error_flag           VARCHAR2 (1) := 'N';
   p_error_msg            VARCHAR2 (4000) := NULL;
   p_method               VARCHAR2 (10) := 'PATCH';
   p_response             CLOB;
   lb_req_payload         CLOB;
   lv_req_payload_begin   VARCHAR2 (2000);
   lv_req_payload_end     VARCHAR2 (2000);
   lv_append_serials      CLOB;
   lv_qty_payload         VARCHAR2 (1500);
   p_request_body         CLOB;
   V_HEADER   CLOB;
   V_CERT_ID              NUMBER;
BEGIN
   FOR CUR_REC
      IN (SELECT SEV.VENDOR_ID,
                 VCR.VENDOR_NAME,
                 VEV.CLASSIFICATION_ID,
                 VCR.CR_NUMBER,
                 TO_CHAR (VCR.CR_ISSUE_DATE_GREGORIAN, 'YYYY-MM-DD')
                    CR_ISSUE_DATE_GREGORIAN,
                 TO_CHAR (VCR.CONFIRMATION_DATE_GREGORIAN, 'YYYY-MM-DD')
                    CONFIRMATION_DATE_GREGORIAN
            FROM XXVM_SYNC_SELECTED_VENDORS SEV,
                 XXVM_ERP_VENDORS VEV,
                 XXVM_CR_HEADERS VCR
           WHERE     SEV.VENDOR_ID = VEV.VENDOR_ID -- AND SEV.REQUEST_ID = P_REQUEST_ID
                 AND VCR.CR_LANGUAGE = 'ar'
                 AND VCR.VENDOR_RECORD_ID = VEV.RECORD_ID
    AND NVL (UPPER (SEV.EXECUTION_STATUS), 'X') = 'SUCCESS'
   
    and vev.LAST_UPDATED_DATE<>trunc(SYSDATE)
    )
   LOOP
   
 V_HEADER := '{
"attributes": [
{
"name":"Content-Type",
"value":"application/json"
}
]
}'
    ;
 
      lv_req_payload_begin :=
            '{
                  "AlternateName": "'
         || cur_rec.VENDOR_NAME
         || '", 
            "DFF": [';

      lv_append_serials :=
            '{
                            "supplierArabicName": "'
         || CUR_REC.VENDOR_NAME
         || '"
                            }';

      lv_req_payload_end := ' ]
                   
}';
      lb_req_payload :=
         lv_req_payload_begin || lv_append_serials || lv_req_payload_end;

       XXFDH_UTILITIES_DIRECT_PKG.REQUEST_REST_ENDPOINT (
         P_SERVICE_URL           => V_DP_URL,
         P_SYSTEM                => 'FUSION',
         P_URI                   => V_SAAS_URI || '/' || cur_rec.VENDOR_ID,
         P_METHOD                => p_method,
         P_HEADER                => V_HEADER,
         P_REQUEST_BODY          => lb_req_payload,
         P_EXTERNAL_MESSAGE_ID   => NULL,
         P_ERROR_FLAG            => p_error_flag,
         P_ERROR_MSG             => p_error_msg,
         P_CLOB_OUTPUT           => p_response);
 

         IF NVL (p_error_flag, 'Y') = 'N' AND p_response IS NOT NULL
         THEN
      INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,
                                                   REQ_PAYLOAD,
                                                   RES_PAYLOAD,
                                                   STATUS,
                                                   ERROR_MSG,
                                                   CREATION_DATE,TRANSACTION_TYPE)
           VALUES (cur_rec.VENDOR_ID,
                 lb_req_payload,
                   p_response,
                   'SUCCESS',
                   p_error_msg,
                   SYSDATE,
                   'Update Name'); 
                   else
       INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,
                                                   REQ_PAYLOAD,
                                                   RES_PAYLOAD,
                                                   STATUS,
                                                   ERROR_MSG,
                                                   CREATION_DATE,TRANSACTION_TYPE)
           VALUES (cur_rec.VENDOR_ID,
                 lb_req_payload,
                   p_response,
                   'ERROR',
                   p_error_msg,
                   SYSDATE,
                   'Update Name');
                   end if;
           
                   

       IF cur_rec.CLASSIFICATION_ID is NULL
      THEN

         lb_req_payload :=
               '{
               
               "ClassificationCode": "LOCAL VENDOR",
               "Classification": "Local Vendor",
               "CertifyingAgency": "Certificate of Commercial Registration",
               "CertificateStartDate": "'
            || cur_rec.CR_ISSUE_DATE_GREGORIAN
            || '",
               "CertificateExpirationDate": "'
            || cur_rec.CONFIRMATION_DATE_GREGORIAN
            || '"
                }';
         XXFDH_UTILITIES_DIRECT_PKG.REQUEST_REST_ENDPOINT (
            P_SERVICE_URL           => V_DP_URL,
            P_SYSTEM                => 'FUSION',
            P_URI                   =>    V_SAAS_URI
                                       || '/'
                                       || cur_rec.VENDOR_ID
                                       || '/child/businessClassifications',
            P_METHOD                => 'POST',
            P_HEADER                => V_HEADER,
            P_REQUEST_BODY          => lb_req_payload,
            P_EXTERNAL_MESSAGE_ID   => NULL,
            P_ERROR_FLAG            => p_error_flag,
            P_ERROR_MSG             => p_error_msg,
            P_CLOB_OUTPUT           => p_response);

         IF NVL (p_error_flag, 'Y') = 'N' AND p_response IS NOT NULL
         THEN
           APEX_JSON.PARSE (p_response);
            V_CERT_ID := APEX_JSON.GET_VARCHAR2 ('ClassificationId');

            IF     V_CERT_ID <> NULL

            THEN
               INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,CERT_ID,
                                                            REQ_PAYLOAD,
                                                            RES_PAYLOAD,
                                                            STATUS,
                                                            ERROR_MSG,
                                                            CREATION_DATE,
                                                            TRANSACTION_TYPE)
                    VALUES (cur_rec.VENDOR_ID,V_CERT_ID,
                            lb_req_payload,
                            p_response,
                            'SUCCESS',
                            p_error_msg,
                            SYSDATE,
                            'Create Classification');
            ELSIF    V_CERT_ID IS NULL

            THEN
               INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,CERT_ID,
                                                            REQ_PAYLOAD,
                                                            RES_PAYLOAD,
                                                            STATUS,
                                                            ERROR_MSG,
                                                            CREATION_DATE,
                                                            TRANSACTION_TYPE)
                    VALUES (cur_rec.VENDOR_ID,V_CERT_ID,
                            lb_req_payload,
                            p_response,
                            'FAILD',
                            p_error_msg,
                            SYSDATE,
                            'Create Classification');
            END IF;
         END IF;
      ELSE
         lb_req_payload :=
               '{
                  "CertificateStartDate": "'
            || cur_rec.CR_ISSUE_DATE_GREGORIAN
            || '",
            "CertificateExpirationDate": "'
            || cur_rec.CONFIRMATION_DATE_GREGORIAN
            || '"
            }';

         XXFDH_UTILITIES_DIRECT_PKG.REQUEST_REST_ENDPOINT (
            P_SERVICE_URL           => V_DP_URL,
            P_SYSTEM                => 'FUSION',
            P_URI                   =>    V_SAAS_URI|| '/'|| cur_rec.VENDOR_ID||'/child/businessClassifications/'|| cur_rec.CLASSIFICATION_ID,
            P_METHOD                => p_method,
            P_HEADER                => V_HEADER,
            P_REQUEST_BODY          => lb_req_payload,
            P_EXTERNAL_MESSAGE_ID   => NULL,
            P_ERROR_FLAG            => p_error_flag,
            P_ERROR_MSG             => p_error_msg,
            P_CLOB_OUTPUT           => p_response);

        

         IF NVL (p_error_flag, 'Y') = 'N' AND p_response IS NOT NULL
         THEN
            APEX_JSON.PARSE (p_response);
            V_CERT_ID := APEX_JSON.GET_VARCHAR2 ('ClassificationId');

            IF     V_CERT_ID IS NOT NULL

            THEN
               INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,CERT_ID,
                                                            REQ_PAYLOAD,
                                                            RES_PAYLOAD,
                                                            STATUS,
                                                            ERROR_MSG,
                                                            CREATION_DATE,
                                                            TRANSACTION_TYPE)
                    VALUES (cur_rec.VENDOR_ID,V_CERT_ID,
                            lb_req_payload,
                            p_response,
                            'SUCCESS',
                            p_error_msg,
                            SYSDATE,
                            'Update Classification');
            ELSIF    V_CERT_ID IS NULL

            THEN
               INSERT INTO apps.XXUPDATE_ERP_VENDORS_LOG_T (VENDOR_ID,CERT_ID,
                                                            REQ_PAYLOAD,
                                                            RES_PAYLOAD,
                                                            STATUS,
                                                            ERROR_MSG,
                                                            CREATION_DATE,
                                                            TRANSACTION_TYPE)
                    VALUES (cur_rec.VENDOR_ID,V_CERT_ID,
                            lb_req_payload,
                            p_response,
                            'FAILD',
                            p_error_msg,
                            SYSDATE,
                            'Update Classification');
            END IF;
         END IF;
       END IF;
   END LOOP;
END UPDATE_ERP_VENDORS;
FUNCTION TO_BOOL_FLAG (P_VAL VARCHAR2)
   RETURN VARCHAR2
IS
BEGIN
   IF P_VAL IS NULL
   THEN
      RETURN NULL;
   ELSIF LOWER (P_VAL) IN ('true',
                           '1',
                           'y',
                           'yes')
   THEN
      RETURN 'Y';
   ELSIF LOWER (P_VAL) IN ('false',
                           '0',
                           'n',
                           'no')
   THEN
      RETURN 'N';
   ELSE
      RETURN P_VAL;
   END IF;
END TO_BOOL_FLAG;

FUNCTION GET_CR_EXPIRY_DATE (P_VENDOR_ID NUMBER)
   RETURN DATE
IS
   V_EXPIRY_DATE   DATE := NULL;
BEGIN
   SELECT NVL (VCH.CONFIRMATION_DATE_GREGORIAN, VEV.CR_EXPIRY_DATE)
             CR_EXPIRY_DATE
     INTO V_EXPIRY_DATE
     FROM XXVM_ERP_VENDORS VEV, XXVM_CR_HEADERS VCH
    WHERE     VEV.RECORD_ID = VCH.VENDOR_RECORD_ID(+)
          AND VEV.VENDOR_ID = P_VENDOR_ID;

   RETURN V_EXPIRY_DATE;
EXCEPTION
   WHEN OTHERS
   THEN
      RETURN SYSDATE + 1;
END GET_CR_EXPIRY_DATE;

END XXVM_THIQAH_PKG;
/
