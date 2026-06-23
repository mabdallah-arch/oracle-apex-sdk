CREATE OR REPLACE PACKAGE APPS.XXFDH_UTILITIES_DIRECT_PKG
AS
   PROCEDURE REQUEST_BI_REPORT (
      P_SERVICE_URL   IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM        IN     VARCHAR2 DEFAULT 'FUSION',
      P_REPORT_PATH   IN     VARCHAR2,
      P_PARAMETERS    IN     XXHR_PARAMETERS_LIST_TBL_TYPE,
      P_ERROR_FLAG       OUT VARCHAR2,
      P_ERROR_MSG        OUT VARCHAR2,
      P_CLOB_OUTPUT      OUT CLOB);

   PROCEDURE REQUEST_REST_ENDPOINT (
      P_SERVICE_URL           IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_METHOD                IN     VARCHAR2 DEFAULT 'GET', -- if post should provide the P_REQUEST_BODY parameter
      P_HEADER                IN     VARCHAR2 DEFAULT NULL,
      P_REQUEST_BODY          IN     CLOB DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_USERNAME              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_USER,
      P_PASSWORD              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_PASS,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_CLOB_OUTPUT              OUT CLOB);

   PROCEDURE REQUEST_REST_ENDPOINT_BLOB (
      P_SERVICE_URL           IN     VARCHAR2,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_METHOD                IN     VARCHAR2 DEFAULT 'GET', -- if post should provide the P_REQUEST_BODY parameter
      P_HEADER                IN     VARCHAR2 DEFAULT NULL,
      P_REQUEST_BODY          IN     CLOB DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_USERNAME              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_USER,
      P_PASSWORD              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_PASS,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_BLOB_OUTPUT              OUT BLOB);

   PROCEDURE REQUEST_SOAP_ENDPOINT (
      P_SERVICE_URL           IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_REQUEST_BODY          IN     CLOB,
      P_PARSE_XPATH           IN     VARCHAR2 DEFAULT NULL,
      P_PARSE_NS              IN     VARCHAR2 DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_CLOB_OUTPUT              OUT CLOB);

   FUNCTION TO_BASE64 (T IN VARCHAR2)
      RETURN VARCHAR2;

   FUNCTION FROM_BASE64 (T IN VARCHAR2)
      RETURN VARCHAR2;

   FUNCTION DECODEBASE64 (INBASE64CHAR IN OUT NOCOPY CLOB)
      RETURN CLOB;

   PROCEDURE RUN_QUERY (P_QUERY     IN     CLOB,
                        P_RESULTS      OUT CLOB,
                        P_STATUS       OUT VARCHAR2);
END XXFDH_UTILITIES_DIRECT_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXFDH_UTILITIES_DIRECT_PKG
AS
   PROCEDURE REQUEST_BI_REPORT (
      P_SERVICE_URL   IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM        IN     VARCHAR2 DEFAULT 'FUSION',
      P_REPORT_PATH   IN     VARCHAR2,
      P_PARAMETERS    IN     XXHR_PARAMETERS_LIST_TBL_TYPE,
      P_ERROR_FLAG       OUT VARCHAR2,
      P_ERROR_MSG        OUT VARCHAR2,
      P_CLOB_OUTPUT      OUT CLOB)
   IS
      CLOBORIGINAL         CLOB;
      CLOBINBASE64         CLOB;
      N                    PLS_INTEGER := 0;
      L_XML                XMLTYPE;
      L_RESULT             CLOB;
      L_SEQ                VARCHAR2 (200);
      L_LOG_ID             NUMBER;
      --        l_clob             CLOB;
      L_RAW                RAW (32767);
      L_AMT                NUMBER := 7700;
      L_OFFSET             NUMBER := 1;
      L_TEMP               VARCHAR2 (32767);

      L_BODY               VARCHAR2 (32767);
      L_REQUEST            VARCHAR2 (32767);
      L_PARAMETERS_EXIST   VARCHAR2 (30);
   BEGIN
      SELECT 'FDH_' || TO_CHAR (XXFDH_DP_MSG_SEQ.NEXTVAL)
        INTO L_SEQ
        FROM DUAL;

      FOR I IN P_PARAMETERS.FIRST .. P_PARAMETERS.LAST
      LOOP
         IF P_PARAMETERS (I).PARAMETER_NAME IS NULL
         THEN
            L_PARAMETERS_EXIST := 'FALSE';
         ELSE
            L_PARAMETERS_EXIST := 'TRUE';
         END IF;

         EXIT;
      END LOOP;

      L_REQUEST :=
         '<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/" xmlns:pub="http://xmlns.oracle.com/oxp/service/PublicReportService">
               <soap:Header/>
               <soap:Body>
                  <pub:runReport>
                     <pub:reportRequest>';

      IF L_PARAMETERS_EXIST = 'TRUE'
      THEN
         L_REQUEST := L_REQUEST || '<pub:parameterNameValues>';


         FOR I IN P_PARAMETERS.FIRST .. P_PARAMETERS.LAST
         LOOP
            L_REQUEST :=
                  L_REQUEST
               || '<pub:item>
                              <pub:name>'
               || P_PARAMETERS (I).PARAMETER_NAME
               || '</pub:name>
                              <pub:values>
                                 <pub:item>'
               || P_PARAMETERS (I).PARAMETER_VALUE
               || '</pub:item>   
                              </pub:values>
                           </pub:item>';
         END LOOP;

         L_REQUEST := L_REQUEST || '</pub:parameterNameValues>';
      END IF;

      L_REQUEST :=
            L_REQUEST
         || '<pub:reportAbsolutePath>'
         || P_REPORT_PATH
         || '</pub:reportAbsolutePath>
                        <pub:sizeOfDataChunkDownload>-1</pub:sizeOfDataChunkDownload>
                     </pub:reportRequest>
                     <pub:userID>'
         || XXIP_UTILS.FUSION_USER
         || '</pub:userID>
                     <pub:password>'
         || XXIP_UTILS.FUSION_PASS
         || '</pub:password>
                </pub:runReport>
               </soap:Body>
            </soap:Envelope>';

      INSERT INTO XXFDH_DP_REQUEST_LOG LL (LL.SERVICE_URL,
                                           LL.REQUEST_CONTENT,
                                           LL.RESPONSE_CONTENT,
                                           LL.OUTPUT_CONTENT,
                                           LL.CREATION_DATE,
                                           LL.LAST_UPDATED_DATE,
                                           LL.MESSAGE_ID,
                                           LL.DP_SYSTEM,
                                           LL.SERVICE_URI)
           VALUES (XXIP_UTILS.FUSION_URL,
                   L_REQUEST,
                   NULL,
                   NULL,
                   SYSDATE,
                   NULL,
                   L_SEQ,
                   P_SYSTEM,
                   P_REPORT_PATH)
           RETURN LOG_ID
             INTO L_LOG_ID;

      COMMIT;

      APEX_WEB_SERVICE.G_REQUEST_HEADERS.DELETE;
      L_XML :=
         APEX_WEB_SERVICE.MAKE_REQUEST (
            P_URL                =>    XXIP_UTILS.FUSION_URL
                                    || 'xmlpserver/services/PublicReportService',
--            P_VERSION            => '1.2',
            P_ACTION             => 'runReport',
            P_ENVELOPE           => L_REQUEST,
            P_TRANSFER_TIMEOUT   => 600,
            P_USERNAME           => XXIP_UTILS.FUSION_USER,
            P_PASSWORD           => XXIP_UTILS.FUSION_PASS);

      L_RESULT :=
         APEX_WEB_SERVICE.PARSE_XML_CLOB (
            P_XML     => L_XML,
            P_XPATH   => '//runReportResponse/runReportReturn/reportBytes/text()',
            P_NS      => 'xmlns=http://xmlns.oracle.com/oxp/service/PublicReportService');

      CLOBINBASE64 := L_RESULT;

      N := 0;
      CLOBORIGINAL := NULL;

      CLOBORIGINAL := DECODEBASE64 (CLOBINBASE64);

      UPDATE XXFDH_DP_REQUEST_LOG LL
         SET LL.RESPONSE_CONTENT = L_XML.GETCLOBVAL (),
             LL.OUTPUT_CONTENT = CLOBORIGINAL,
             LL.LAST_UPDATED_DATE = SYSDATE,
             LL.REQUEST_STATUS = 'SUCCESS'
       WHERE LOG_ID = L_LOG_ID;

      COMMIT;

      P_CLOB_OUTPUT := CLOBORIGINAL;
      P_ERROR_FLAG := 'N';
      P_ERROR_MSG := NULL;
   EXCEPTION
      WHEN OTHERS
      THEN
         UPDATE XXFDH_DP_REQUEST_LOG LL
            SET LL.RESPONSE_CONTENT = L_XML.GETCLOBVAL (),
                LL.OUTPUT_CONTENT = CLOBORIGINAL,
                LL.LAST_UPDATED_DATE = SYSDATE,
                LL.MESSAGE_ID = L_SEQ,
                LL.REQUEST_STATUS =
                      DBMS_UTILITY.FORMAT_ERROR_STACK
                   || ' - '
                   || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE
          WHERE LOG_ID = L_LOG_ID;

         COMMIT;

         P_ERROR_FLAG := 'Y';
         P_ERROR_MSG :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END REQUEST_BI_REPORT;

   PROCEDURE REQUEST_REST_ENDPOINT (
      P_SERVICE_URL           IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_METHOD                IN     VARCHAR2 DEFAULT 'GET', -- if post should provide the P_REQUEST_BODY parameter
      P_HEADER                IN     VARCHAR2 DEFAULT NULL,
      P_REQUEST_BODY          IN     CLOB DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_USERNAME              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_USER,
      P_PASSWORD              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_PASS,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_CLOB_OUTPUT              OUT CLOB)
   IS
      L_BODY     CLOB;
      V_RESP     CLOB;
      L_SEQ      VARCHAR2 (200);
      L_LOG_ID   NUMBER;
   --        V_JSON       JSON;
   BEGIN
      SELECT 'FDH_' || TO_CHAR (XXFDH_DP_MSG_SEQ.NEXTVAL)
        INTO L_SEQ
        FROM DUAL;


      INSERT INTO XXFDH_DP_REQUEST_LOG LL (LL.SERVICE_URL,
                                           LL.REQUEST_CONTENT,
                                           LL.HEADER,
                                           LL.RESPONSE_CONTENT,
                                           LL.OUTPUT_CONTENT,
                                           LL.CREATION_DATE,
                                           LL.LAST_UPDATED_DATE,
                                           LL.MESSAGE_ID,
                                           LL.DP_SYSTEM,
                                           LL.EXTERNAL_MESSAGE_ID,
                                           LL.SERVICE_URI)
           VALUES (NVL (P_SERVICE_URL, XXIP_UTILS.FUSION_URL),
                   P_REQUEST_BODY,
                   P_HEADER,
                   NULL,
                   NULL,
                   SYSDATE,
                   NULL,
                   L_SEQ,
                   P_SYSTEM,
                   P_EXTERNAL_MESSAGE_ID,
                   P_URI)
           RETURN LOG_ID
             INTO L_LOG_ID;

      COMMIT;

      IF P_HEADER IS NOT NULL
      THEN
         APEX_JSON.PARSE (P_SOURCE => P_HEADER);

         FOR I IN 1 .. APEX_JSON.GET_COUNT (P_PATH => 'attributes')
         LOOP
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (I).NAME :=
               APEX_JSON.GET_VARCHAR2 (P_PATH   => 'attributes[%d].name',
                                       P0       => I);
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (I).VALUE :=
               APEX_JSON.GET_VARCHAR2 (P_PATH   => 'attributes[%d].value',
                                       P0       => I);
         END LOOP;
      END IF;

      V_RESP :=
         APEX_WEB_SERVICE.MAKE_REST_REQUEST (
            P_URL                => NVL (P_SERVICE_URL, XXIP_UTILS.FUSION_URL) || P_URI,
            P_HTTP_METHOD        => P_METHOD,
            P_BODY               => P_REQUEST_BODY,
            P_USERNAME           => P_USERNAME,
            P_TRANSFER_TIMEOUT   => 600,
            P_PASSWORD           => P_PASSWORD);


      UPDATE XXFDH_DP_REQUEST_LOG LL
         SET LL.RESPONSE_CONTENT = V_RESP,
             LL.OUTPUT_CONTENT = V_RESP,
             LL.LAST_UPDATED_DATE = SYSDATE,
             LL.MESSAGE_ID = L_SEQ,
             LL.REQUEST_STATUS = 'SUCCESS'
       WHERE LOG_ID = L_LOG_ID;

      P_CLOB_OUTPUT := V_RESP;

      P_ERROR_FLAG := 'N';
      P_ERROR_MSG := NULL;
   EXCEPTION
      WHEN OTHERS
      THEN
         UPDATE XXFDH_DP_REQUEST_LOG LL
            SET LL.RESPONSE_CONTENT = V_RESP,
                LL.OUTPUT_CONTENT = V_RESP,
                LL.LAST_UPDATED_DATE = SYSDATE,
                LL.MESSAGE_ID = L_SEQ,
                LL.REQUEST_STATUS =
                      DBMS_UTILITY.FORMAT_ERROR_STACK
                   || ' - '
                   || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE
          WHERE LOG_ID = L_LOG_ID;

         COMMIT;

         P_ERROR_FLAG := 'Y';
         P_ERROR_MSG :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END REQUEST_REST_ENDPOINT;

   PROCEDURE REQUEST_REST_ENDPOINT_BLOB (
      P_SERVICE_URL           IN     VARCHAR2,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_METHOD                IN     VARCHAR2 DEFAULT 'GET', -- if post should provide the P_REQUEST_BODY parameter
      P_HEADER                IN     VARCHAR2 DEFAULT NULL,
      P_REQUEST_BODY          IN     CLOB DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_USERNAME              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_USER,
      P_PASSWORD              IN     VARCHAR2 DEFAULT XXIP_UTILS.FUSION_PASS,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_BLOB_OUTPUT              OUT BLOB)
   IS
      L_BODY     CLOB;
      V_RESP     BLOB;
      L_SEQ      VARCHAR2 (200);
      L_LOG_ID   NUMBER;
   --        V_JSON       JSON;
   BEGIN
      SELECT 'FDH_' || TO_CHAR (XXFDH_DP_MSG_SEQ.NEXTVAL)
        INTO L_SEQ
        FROM DUAL;

      INSERT INTO XXFDH_DP_REQUEST_LOG LL (LL.SERVICE_URL,
                                           LL.REQUEST_CONTENT,
                                           LL.HEADER,
                                           LL.RESPONSE_CONTENT,
                                           LL.OUTPUT_CONTENT,
                                           LL.CREATION_DATE,
                                           LL.LAST_UPDATED_DATE,
                                           LL.MESSAGE_ID,
                                           LL.DP_SYSTEM,
                                           LL.EXTERNAL_MESSAGE_ID,
                                           LL.SERVICE_URI)
           VALUES (P_SERVICE_URL,
                   P_REQUEST_BODY,
                   P_HEADER,
                   NULL,
                   NULL,
                   SYSDATE,
                   NULL,
                   L_SEQ,
                   P_SYSTEM,
                   P_EXTERNAL_MESSAGE_ID,
                   P_URI)
           RETURN LOG_ID
             INTO L_LOG_ID;

      COMMIT;

      IF P_HEADER IS NOT NULL
      THEN
         APEX_JSON.PARSE (P_SOURCE => P_HEADER);

         FOR I IN 1 .. APEX_JSON.GET_COUNT (P_PATH => 'attributes')
         LOOP
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (I).NAME :=
               APEX_JSON.GET_VARCHAR2 (P_PATH   => 'attributes[%d].name',
                                       P0       => I);
            APEX_WEB_SERVICE.G_REQUEST_HEADERS (I).VALUE :=
               APEX_JSON.GET_VARCHAR2 (P_PATH   => 'attributes[%d].value',
                                       P0       => I);
         END LOOP;
      END IF;

      V_RESP :=
         APEX_WEB_SERVICE.MAKE_REST_REQUEST_B (
            P_URL                => NVL (P_SERVICE_URL, XXIP_UTILS.FUSION_URL) || P_URI,
            P_HTTP_METHOD        => P_METHOD,
            P_BODY               => P_REQUEST_BODY,
            P_USERNAME           => P_USERNAME,
            P_TRANSFER_TIMEOUT   => 600,
            P_PASSWORD           => P_PASSWORD);

      --DBMS_OUTPUT.PUT_LINE ('V_RESP = ' || V_RESP);


      UPDATE XXFDH_DP_REQUEST_LOG LL
         SET LL.LAST_UPDATED_DATE = SYSDATE,
             LL.MESSAGE_ID = L_SEQ,
             LL.REQUEST_STATUS = 'SUCCESS'
       WHERE LOG_ID = L_LOG_ID;

      P_BLOB_OUTPUT := V_RESP;

      P_ERROR_FLAG := 'N';
      P_ERROR_MSG := NULL;
   EXCEPTION
      WHEN OTHERS
      THEN
         UPDATE XXFDH_DP_REQUEST_LOG LL
            SET LL.RESPONSE_CONTENT = V_RESP,
                LL.OUTPUT_CONTENT = V_RESP,
                LL.LAST_UPDATED_DATE = SYSDATE,
                LL.MESSAGE_ID = L_SEQ,
                LL.REQUEST_STATUS =
                      DBMS_UTILITY.FORMAT_ERROR_STACK
                   || ' - '
                   || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE
          WHERE LOG_ID = L_LOG_ID;

         COMMIT;

         P_ERROR_FLAG := 'Y';
         P_ERROR_MSG :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END REQUEST_REST_ENDPOINT_BLOB;

   PROCEDURE REQUEST_SOAP_ENDPOINT (
      P_SERVICE_URL           IN     VARCHAR2 DEFAULT NULL,
      P_SYSTEM                IN     VARCHAR2 DEFAULT 'FUSION',
      P_URI                   IN     VARCHAR2,
      P_REQUEST_BODY          IN     CLOB,
      P_PARSE_XPATH           IN     VARCHAR2 DEFAULT NULL,
      P_PARSE_NS              IN     VARCHAR2 DEFAULT NULL,
      P_EXTERNAL_MESSAGE_ID   IN     VARCHAR2 DEFAULT NULL,
      P_ERROR_FLAG               OUT VARCHAR2,
      P_ERROR_MSG                OUT VARCHAR2,
      P_CLOB_OUTPUT              OUT CLOB)
   IS
      L_BODY     CLOB;
      L_SEQ      VARCHAR2 (200);
      L_LOG_ID   NUMBER;

      L_XML      XMLTYPE;
      L_RESULT   CLOB := NULL;
   --        V_JSON       JSON;

   BEGIN
      SELECT 'FDH_' || TO_CHAR (XXFDH_DP_MSG_SEQ.NEXTVAL)
        INTO L_SEQ
        FROM DUAL;


      INSERT INTO XXFDH_DP_REQUEST_LOG LL (LL.SERVICE_URL,
                                           LL.REQUEST_CONTENT,
                                           LL.RESPONSE_CONTENT,
                                           LL.OUTPUT_CONTENT,
                                           LL.CREATION_DATE,
                                           LL.LAST_UPDATED_DATE,
                                           LL.MESSAGE_ID,
                                           LL.DP_SYSTEM,
                                           LL.EXTERNAL_MESSAGE_ID,
                                           LL.SERVICE_URI)
           VALUES (XXIP_UTILS.FUSION_URL,
                   P_REQUEST_BODY,
                   NULL,
                   NULL,
                   SYSDATE,
                   NULL,
                   L_SEQ,
                   P_SYSTEM,
                   P_EXTERNAL_MESSAGE_ID,
                   P_URI)
           RETURN LOG_ID
             INTO L_LOG_ID;

      COMMIT;

      L_XML :=
         APEX_WEB_SERVICE.MAKE_REQUEST (
            P_URL                => XXIP_UTILS.FUSION_URL || P_URI,
            P_ENVELOPE           => P_REQUEST_BODY,
            P_TRANSFER_TIMEOUT   => 600,
            P_USERNAME           => XXIP_UTILS.FUSION_USER,
            P_PASSWORD           => XXIP_UTILS.FUSION_PASS);

      IF P_PARSE_XPATH IS NOT NULL
      THEN
         L_RESULT :=
            APEX_WEB_SERVICE.PARSE_XML_CLOB (P_XML     => L_XML,
                                             P_XPATH   => P_PARSE_XPATH,
                                             P_NS      => P_PARSE_NS);
      END IF;

      UPDATE XXFDH_DP_REQUEST_LOG LL
         SET LL.RESPONSE_CONTENT = L_XML.GETCLOBVAL (),
             LL.OUTPUT_CONTENT = NVL (L_RESULT, L_XML.GETCLOBVAL ()),
             LL.LAST_UPDATED_DATE = SYSDATE,
             LL.REQUEST_STATUS = 'SUCCESS'
       WHERE LOG_ID = L_LOG_ID;

      COMMIT;

      P_CLOB_OUTPUT := NVL (L_RESULT, L_XML.GETCLOBVAL ());
      P_ERROR_FLAG := 'N';
      P_ERROR_MSG := NULL;
   EXCEPTION
      WHEN OTHERS
      THEN
         UPDATE XXFDH_DP_REQUEST_LOG LL
            SET LL.RESPONSE_CONTENT = L_XML.GETCLOBVAL (),
                LL.OUTPUT_CONTENT = NVL (L_RESULT, L_XML.GETCLOBVAL ()),
                LL.LAST_UPDATED_DATE = SYSDATE,
                LL.MESSAGE_ID = L_SEQ,
                LL.REQUEST_STATUS =
                      DBMS_UTILITY.FORMAT_ERROR_STACK
                   || ' - '
                   || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE
          WHERE LOG_ID = L_LOG_ID;

         COMMIT;

         P_ERROR_FLAG := 'Y';
         P_ERROR_MSG :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END REQUEST_SOAP_ENDPOINT;

   FUNCTION TO_BASE64 (T IN VARCHAR2)
      RETURN VARCHAR2
   IS
   BEGIN
      RETURN UTL_RAW.CAST_TO_VARCHAR2 (
                UTL_ENCODE.BASE64_ENCODE (UTL_RAW.CAST_TO_RAW (T)));
   END TO_BASE64;

   FUNCTION FROM_BASE64 (T IN VARCHAR2)
      RETURN VARCHAR2
   IS
   BEGIN
      RETURN UTL_I18N.RAW_TO_CHAR (
                UTL_ENCODE.BASE64_DECODE (
                   UTL_I18N.STRING_TO_RAW (T, 'AL32UTF8')) --                       );
                                                          --                       , 'UTF-8');
                ,
                'AL32UTF8');
   --                       ,
   --                       'WE8ISO8859P1'
   --                       );
   END FROM_BASE64;

   FUNCTION DECODEBASE64 (INBASE64CHAR IN OUT NOCOPY CLOB)
      RETURN CLOB
   IS
      BLOB_LOC       BLOB;
      CLOB_TRIM      CLOB;
      RES            CLOB;

      LANG_CONTEXT   INTEGER := DBMS_LOB.DEFAULT_LANG_CTX;
      DEST_OFFSET    INTEGER := 1;
      SRC_OFFSET     INTEGER := 1;
      READ_OFFSET    INTEGER := 1;
      WARNING        INTEGER;
      CLOBLEN        INTEGER := DBMS_LOB.GETLENGTH (INBASE64CHAR);

      AMOUNT         INTEGER := 1440;         -- must be a whole multiple of 4
      BUFFER         RAW (1440);
      STRINGBUFFER   VARCHAR2 (1440);
   -- BASE64 characters are always simple ASCII. Thus you get never any Mulit-Byte character and having the same size as 'amount' is sufficient

   BEGIN
      IF INBASE64CHAR IS NULL OR NVL (CLOBLEN, 0) = 0
      THEN
         RETURN NULL;
      ELSIF CLOBLEN <= 32000
      THEN
         RETURN UTL_I18N.RAW_TO_CHAR (
                   UTL_ENCODE.BASE64_DECODE (
                      UTL_I18N.STRING_TO_RAW (INBASE64CHAR, 'AL32UTF8')),
                   'AL32UTF8');
      END IF;

      -- UTL_ENCODE.BASE64_DECODE is limited to 32k, process in chunks if bigger

      -- Remove all NEW_LINE from base64 string
      CLOBLEN := DBMS_LOB.GETLENGTH (INBASE64CHAR);
      DBMS_LOB.CREATETEMPORARY (CLOB_TRIM, TRUE);

      LOOP
         EXIT WHEN READ_OFFSET > CLOBLEN;
         STRINGBUFFER :=
            REPLACE (
               REPLACE (DBMS_LOB.SUBSTR (INBASE64CHAR, AMOUNT, READ_OFFSET),
                        CHR (13),
                        NULL),
               CHR (10),
               NULL);
         DBMS_LOB.WRITEAPPEND (CLOB_TRIM,
                               LENGTH (STRINGBUFFER),
                               STRINGBUFFER);
         READ_OFFSET := READ_OFFSET + AMOUNT;
      END LOOP;

      READ_OFFSET := 1;
      CLOBLEN := DBMS_LOB.GETLENGTH (CLOB_TRIM);
      DBMS_LOB.CREATETEMPORARY (BLOB_LOC, TRUE);

      LOOP
         EXIT WHEN READ_OFFSET > CLOBLEN;
         BUFFER :=
            UTL_ENCODE.BASE64_DECODE (
               UTL_I18N.STRING_TO_RAW (
                  DBMS_LOB.SUBSTR (CLOB_TRIM, AMOUNT, READ_OFFSET),
                  'AL32UTF8'));
         DBMS_LOB.WRITEAPPEND (BLOB_LOC, DBMS_LOB.GETLENGTH (BUFFER), BUFFER);
         READ_OFFSET := READ_OFFSET + AMOUNT;
      END LOOP;

      DBMS_LOB.CREATETEMPORARY (RES, TRUE);
      DBMS_LOB.CONVERTTOCLOB (RES,
                              BLOB_LOC,
                              DBMS_LOB.LOBMAXSIZE,
                              DEST_OFFSET,
                              SRC_OFFSET,
                              NLS_CHARSET_ID ('AL32UTF8'),
                              LANG_CONTEXT,
                              WARNING);

      DBMS_LOB.FREETEMPORARY (BLOB_LOC);
      DBMS_LOB.FREETEMPORARY (CLOB_TRIM);
      RETURN RES;
   END DECODEBASE64;


   PROCEDURE RUN_QUERY (P_QUERY     IN     CLOB,
                        P_RESULTS      OUT CLOB,
                        P_STATUS       OUT VARCHAR2)
   IS
      P_QUERY_TEMP           CLOB := P_QUERY;
      CLOBLEN                INTEGER := DBMS_LOB.GETLENGTH (P_QUERY_TEMP);
      V_QUERY1               VARCHAR2 (32000) := NULL;
      V_QUERY2               VARCHAR2 (32000) := NULL;
      V_QUERY3               VARCHAR2 (32000) := NULL;
      V_QUERY4               VARCHAR2 (32000) := NULL;
      V_QUERY5               VARCHAR2 (32000) := NULL;
      V_STATUS               VARCHAR2 (32000) := 'Success';

      V_PARAMETER_LIST_TBL   XXHR_PARAMETERS_LIST_TBL_TYPE
                                := XXHR_PARAMETERS_LIST_TBL_TYPE ();
      V_PARMETERS_REC        XXHR_PARAMETERS_LIST_REC_TYPE;
      V_ERROR_FLAG           VARCHAR2 (255) := NULL;
      V_ERROR_MSG            VARCHAR2 (32767) := NULL;
      V_CLOB_OUTPUT          CLOB;
   BEGIN
      IF P_QUERY_TEMP IS NULL OR NVL (CLOBLEN, 0) = 0
      THEN
         V_STATUS := 'Empty queries not supported';
      ELSIF CLOBLEN <= 32000
      THEN
         V_QUERY1 :=
            UTL_RAW.CAST_TO_VARCHAR2 (
               UTL_ENCODE.BASE64_ENCODE (UTL_RAW.CAST_TO_RAW (P_QUERY)));
         V_STATUS := 'Success';
      ELSIF CLOBLEN > 32000 AND CLOBLEN <= 160000
      THEN
         V_QUERY1 :=
            UTL_RAW.CAST_TO_VARCHAR2 (
               UTL_ENCODE.BASE64_ENCODE (
                  UTL_RAW.CAST_TO_RAW (
                     DBMS_LOB.SUBSTR (P_QUERY_TEMP, 32000, 1))));

         BEGIN
            V_QUERY2 :=
               UTL_RAW.CAST_TO_VARCHAR2 (
                  UTL_ENCODE.BASE64_ENCODE (
                     UTL_RAW.CAST_TO_RAW (
                        DBMS_LOB.SUBSTR (P_QUERY_TEMP, 32000, 32001))));

            IF LENGTH (V_QUERY2) = 32000
            THEN
               BEGIN
                  V_QUERY3 :=
                     UTL_RAW.CAST_TO_VARCHAR2 (
                        UTL_ENCODE.BASE64_ENCODE (
                           UTL_RAW.CAST_TO_RAW (
                              DBMS_LOB.SUBSTR (P_QUERY_TEMP, 32000, 32001))));

                  IF LENGTH (V_QUERY3) = 32000
                  THEN
                     BEGIN
                        V_QUERY4 :=
                           UTL_RAW.CAST_TO_VARCHAR2 (
                              UTL_ENCODE.BASE64_ENCODE (
                                 UTL_RAW.CAST_TO_RAW (
                                    DBMS_LOB.SUBSTR (P_QUERY_TEMP,
                                                     32000,
                                                     32001))));

                        IF LENGTH (V_QUERY4) = 32000
                        THEN
                           BEGIN
                              V_QUERY5 :=
                                 UTL_RAW.CAST_TO_VARCHAR2 (
                                    UTL_ENCODE.BASE64_ENCODE (
                                       UTL_RAW.CAST_TO_RAW (
                                          DBMS_LOB.SUBSTR (P_QUERY_TEMP,
                                                           32000,
                                                           32001))));
                           EXCEPTION
                              WHEN OTHERS
                              THEN
                                 V_QUERY5 := NULL;
                           END;
                        END IF;
                     EXCEPTION
                        WHEN OTHERS
                        THEN
                           V_QUERY4 := NULL;
                     END;
                  END IF;
               EXCEPTION
                  WHEN OTHERS
                  THEN
                     V_QUERY3 := NULL;
               END;
            END IF;
         EXCEPTION
            WHEN OTHERS
            THEN
               V_QUERY2 := NULL;
         END;

         V_STATUS := 'Success';
      ELSIF CLOBLEN > 160000
      THEN
         V_STATUS :=
            'Only queries up to 160,000 characters long are supported';
      END IF;

      IF V_STATUS = 'Success'
      THEN
         IF    V_QUERY1 IS NOT NULL
            OR V_QUERY2 IS NOT NULL
            OR V_QUERY3 IS NOT NULL
            OR V_QUERY4 IS NOT NULL
            OR V_QUERY5 IS NOT NULL
         THEN
            IF V_PARAMETER_LIST_TBL.COUNT > 0
            THEN
               V_PARAMETER_LIST_TBL.DELETE;
            END IF;

            V_PARMETERS_REC :=
               XXHR_PARAMETERS_LIST_REC_TYPE ('query1',
                                              V_QUERY1,
                                              NULL,
                                              NULL);       --I.EMPLOYEE_NUMBER

            V_PARAMETER_LIST_TBL.EXTEND;
            V_PARAMETER_LIST_TBL (V_PARAMETER_LIST_TBL.LAST) :=
               V_PARMETERS_REC;

            V_PARMETERS_REC :=
               XXHR_PARAMETERS_LIST_REC_TYPE ('query2',
                                              V_QUERY2,
                                              NULL,
                                              NULL);

            V_PARAMETER_LIST_TBL.EXTEND;
            V_PARAMETER_LIST_TBL (V_PARAMETER_LIST_TBL.LAST) :=
               V_PARMETERS_REC;

            V_PARMETERS_REC :=
               XXHR_PARAMETERS_LIST_REC_TYPE ('query3',
                                              V_QUERY3,
                                              NULL,
                                              NULL);

            V_PARAMETER_LIST_TBL.EXTEND;
            V_PARAMETER_LIST_TBL (V_PARAMETER_LIST_TBL.LAST) :=
               V_PARMETERS_REC;

            V_PARMETERS_REC :=
               XXHR_PARAMETERS_LIST_REC_TYPE ('query4',
                                              V_QUERY4,
                                              NULL,
                                              NULL);

            V_PARAMETER_LIST_TBL.EXTEND;
            V_PARAMETER_LIST_TBL (V_PARAMETER_LIST_TBL.LAST) :=
               V_PARMETERS_REC;

            V_PARMETERS_REC :=
               XXHR_PARAMETERS_LIST_REC_TYPE ('query5',
                                              V_QUERY5,
                                              NULL,
                                              NULL);

            V_PARAMETER_LIST_TBL.EXTEND;
            V_PARAMETER_LIST_TBL (V_PARAMETER_LIST_TBL.LAST) :=
               V_PARMETERS_REC;
            XXFDH_UTILITIES_DIRECT_PKG.REQUEST_BI_REPORT (
               P_REPORT_PATH   => '/Custom/MobilyCloudSQL/MobilyCloudSQLCSV.xdo',
               P_PARAMETERS    => V_PARAMETER_LIST_TBL,
               P_ERROR_FLAG    => V_ERROR_FLAG,
               P_ERROR_MSG     => V_ERROR_MSG,
               P_CLOB_OUTPUT   => V_CLOB_OUTPUT);

            P_RESULTS := V_CLOB_OUTPUT;

            IF V_CLOB_OUTPUT IS NOT NULL
            THEN
               V_STATUS := 'Success';
            ELSE
               V_STATUS := NVL (V_ERROR_MSG, 'Success');
            END IF;
         ELSE
            P_RESULTS := NULL;
            V_STATUS := 'All Query Parameters are empty';
         END IF;
      ELSIF NVL (V_STATUS, 'Error') <> 'Success'
      THEN
         P_RESULTS := NULL;
      END IF;

      P_STATUS := NVL (V_STATUS, 'Error');
   END RUN_QUERY;
END XXFDH_UTILITIES_DIRECT_PKG;
/
