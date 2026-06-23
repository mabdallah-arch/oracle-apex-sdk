CREATE OR REPLACE PACKAGE APPS.XXIP_RUNTIME_ENGINE_PKG
AS
   PROCEDURE INITIATE_PROCESS_RUN (P_PROCESS_ID       IN     NUMBER,
                                   P_RUN_MODE         IN     VARCHAR2,
                                   P_USER             IN     VARCHAR2,
                                   P_PROCESS_RUN_ID      OUT NUMBER,
                                   P_STATUS              OUT VARCHAR2);

   PROCEDURE UPDATE_PROCESS_RUN_STATUS (
      P_PROCESS_RUN_ID   IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2);

   PROCEDURE INITIATE_FLOW_RUN (P_PROCESS_RUN_ID   IN     NUMBER,
                                P_FLOW_ID          IN     NUMBER,
                                P_USER             IN     VARCHAR2,
                                P_FLOW_RUN_ID         OUT NUMBER,
                                P_STATUS              OUT VARCHAR2);

   PROCEDURE UPDATE_FLOW_RUN_STATUS (
      P_FLOW_RUN_ID      IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2);

   PROCEDURE INITIATE_RUNNING_FLOW_STEP (
      P_PROCESS_RUN_ID   IN     NUMBER,
      P_FLOW_RUN_ID      IN     NUMBER,
      P_STEP_ID          IN     NUMBER,
      P_DATA_SET_QUERY   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STEP_RUN_ID         OUT NUMBER,
      P_STATUS              OUT VARCHAR2);

   PROCEDURE UPDATE_STEP_RUN_STATUS (
      P_STEP_RUN_ID      IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2);

   PROCEDURE RUN_PROCESS (P_PROCESS_ID       IN     NUMBER,
                          P_RUN_MODE         IN     VARCHAR2,
                          P_USER             IN     VARCHAR2,
                          P_PROCESS_RUN_ID      OUT NUMBER,
                          P_STATUS              OUT VARCHAR2);

   PROCEDURE PROGRESS_PROCESS_RUN (P_PROCESS_RUN_ID   IN     NUMBER,
                                   P_USER             IN     VARCHAR2,
                                   P_STATUS              OUT VARCHAR2);

   PROCEDURE EXECUTE_STEP_RUN (P_STEP_RUN_ID   IN     NUMBER,
                               P_USER          IN     VARCHAR2,
                               P_STATUS           OUT VARCHAR2);

   PROCEDURE EXECUTE_SCHEDULED_STEP_RUN (P_STEP_RUN_ID   IN NUMBER,
                                         P_USER          IN VARCHAR2);

   PROCEDURE PREPARE_STEP_RUN_RESULTS (P_STEP_RUN_ID   IN     NUMBER,
                                       P_USER          IN     VARCHAR2,
                                       P_STATUS           OUT VARCHAR2);

   FUNCTION BUILD_DATA_SET_QUERY (P_FROM_STEP_ID     NUMBER,
                                  P_TO_STEP_ID       NUMBER,
                                  P_RETURN_STATUS    VARCHAR2)
      RETURN VARCHAR2;

   PROCEDURE EXECUTE_END_STEP (P_STEP_RUN_ID   IN     NUMBER,
                               P_STEP_ID       IN     NUMBER,
                               P_USER          IN     VARCHAR2,
                               P_STEP_RESULT      OUT VARCHAR2,
                               P_STATUS           OUT VARCHAR2);

   PROCEDURE PURGE_PROCESS_HISTORY (P_PROCESS_RUN_ID   IN     NUMBER,
                                    P_STATUS          OUT VARCHAR2);
END XXIP_RUNTIME_ENGINE_PKG;
/

CREATE OR REPLACE PACKAGE BODY APPS.XXIP_RUNTIME_ENGINE_PKG
AS
   PROCEDURE INITIATE_PROCESS_RUN (P_PROCESS_ID       IN     NUMBER,
                                   P_RUN_MODE         IN     VARCHAR2,
                                   P_USER             IN     VARCHAR2,
                                   P_PROCESS_RUN_ID      OUT NUMBER,
                                   P_STATUS              OUT VARCHAR2)
   IS
      V_SOURCE_NAME            VARCHAR2 (255) := NULL;
      V_RUNNING_PROCESS_FLAG   VARCHAR2 (1) := 'N';
      V_PROCESS_RUN_ID         NUMBER := 0;
      V_STATUS                 VARCHAR2 (32000) := NULL;
   BEGIN
      BEGIN
         SELECT 'Y', IIS.SOURCE_NAME
           INTO V_RUNNING_PROCESS_FLAG, V_SOURCE_NAME
           FROM XXIP_PROCESS_RUNS IPR,
                XXIP_SOURCE_PROCESSES ISP,
                XXIP_INTEGRATION_SOURCES IIS
          WHERE     IPR.PROCESS_ID = P_PROCESS_ID
                AND IPR.RUN_STATUS NOT IN ('COMPLETED', 'ERROR')
                AND IPR.PROCESS_ID = ISP.PROCESS_ID
                AND ISP.SOURCE_ID = IIS.SOURCE_ID;
      EXCEPTION
         WHEN NO_DATA_FOUND
         THEN
            V_RUNNING_PROCESS_FLAG := 'N';
         WHEN OTHERS
         THEN
            V_RUNNING_PROCESS_FLAG := 'Y';
      END;

      IF    NVL (V_RUNNING_PROCESS_FLAG, 'N') = 'N'
         OR V_SOURCE_NAME = 'Workflow Processes'
      THEN
         INSERT INTO XXIP_PROCESS_RUNS (PROCESS_ID,
                                        RUN_MODE,
                                        RUN_STATUS,
                                        CREATED_BY,
                                        CREATION_DATE,
                                        LAST_UPDATED_BY,
                                        LAST_UPDATE_DATE)
              VALUES (P_PROCESS_ID,
                      P_RUN_MODE,
                      'INITIATED',
                      P_USER,
                      SYSDATE,
                      P_USER,
                      SYSDATE)
           RETURNING PROCESS_RUN_ID
                INTO V_PROCESS_RUN_ID;

         COMMIT;
         V_STATUS := 'SUCCESS';
      ELSIF     NVL (V_RUNNING_PROCESS_FLAG, 'N') <> 'N'
            AND V_SOURCE_NAME <> 'Workflow Processes'
      THEN
         V_PROCESS_RUN_ID := 0;
         V_STATUS := 'This process is already running. ';
      END IF;

      P_PROCESS_RUN_ID := V_PROCESS_RUN_ID;
      P_STATUS := V_STATUS;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END INITIATE_PROCESS_RUN;

   PROCEDURE UPDATE_PROCESS_RUN_STATUS (
      P_PROCESS_RUN_ID   IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2)
   IS
   BEGIN
      UPDATE XXIP_PROCESS_RUNS
         SET RUN_STATUS = P_RUN_STATUS,
             STATUS_MESSAGE = P_STATUS_MESSAGE,
             LAST_UPDATED_BY = P_USER,
             LAST_UPDATE_DATE = SYSDATE
       WHERE PROCESS_RUN_ID = P_PROCESS_RUN_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END UPDATE_PROCESS_RUN_STATUS;

   PROCEDURE INITIATE_FLOW_RUN (P_PROCESS_RUN_ID   IN     NUMBER,
                                P_FLOW_ID          IN     NUMBER,
                                P_USER             IN     VARCHAR2,
                                P_FLOW_RUN_ID         OUT NUMBER,
                                P_STATUS              OUT VARCHAR2)
   IS
      V_FLOW_RUN_ID   NUMBER := 0;
   BEGIN
      INSERT INTO XXIP_RUNNING_FLOWS (PROCESS_RUN_ID,
                                      FLOW_ID,
                                      RUN_STATUS,
                                      CREATED_BY,
                                      CREATION_DATE,
                                      LAST_UPDATED_BY,
                                      LAST_UPDATE_DATE)
           VALUES (P_PROCESS_RUN_ID,
                   P_FLOW_ID,
                   'INITIATED',
                   P_USER,
                   SYSDATE,
                   P_USER,
                   SYSDATE)
        RETURNING FLOW_RUN_ID
             INTO V_FLOW_RUN_ID;

      COMMIT;
      P_FLOW_RUN_ID := V_FLOW_RUN_ID;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END INITIATE_FLOW_RUN;

   PROCEDURE UPDATE_FLOW_RUN_STATUS (
      P_FLOW_RUN_ID      IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2)
   IS
   BEGIN
      UPDATE XXIP_RUNNING_FLOWS
         SET RUN_STATUS = P_RUN_STATUS,
             STATUS_MESSAGE = P_STATUS_MESSAGE,
             LAST_UPDATED_BY = P_USER,
             LAST_UPDATE_DATE = SYSDATE
       WHERE FLOW_RUN_ID = P_FLOW_RUN_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END UPDATE_FLOW_RUN_STATUS;

   PROCEDURE INITIATE_RUNNING_FLOW_STEP (
      P_PROCESS_RUN_ID   IN     NUMBER,
      P_FLOW_RUN_ID      IN     NUMBER,
      P_STEP_ID          IN     NUMBER,
      P_DATA_SET_QUERY   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STEP_RUN_ID         OUT NUMBER,
      P_STATUS              OUT VARCHAR2)
   IS
      CURSOR C_STEP_DETAILS
      IS
         SELECT ACTION_TYPE,
                ACTION_RULES_ID,
                BRANCH_STEP_ID,
                CREATED_BY,
                CREATION_DATE,
                LAST_UPDATED_BY,
                LAST_UPDATE_DATE,
                FLOW_ID,
                INVOKE_ONLY_FLAG,
                DEFERRAL_PERIOD_IN_MINUTES,
                STEP_DESCRIPTION
           FROM XXIP_PROCESS_FLOW_STEPS
          WHERE STEP_ID = P_STEP_ID;

      V_STEP_RUN_ID     NUMBER := 0;
      V_STEP_SEQUENCE   NUMBER := 0;
   BEGIN
      FOR I IN C_STEP_DETAILS
      LOOP
         BEGIN
            SELECT NVL (MAX (STEP_SEQUENCE), 0) + 1
              INTO V_STEP_SEQUENCE
              FROM XXIP_RUNNING_FLOW_STEPS
             WHERE     PROCESS_RUN_ID = P_PROCESS_RUN_ID
                   AND FLOW_RUN_ID = P_FLOW_RUN_ID;
         EXCEPTION
            WHEN OTHERS
            THEN
               V_STEP_SEQUENCE := 1;
         END;

         INSERT INTO XXIP_RUNNING_FLOW_STEPS (PROCESS_RUN_ID,
                                              FLOW_RUN_ID,
                                              FLOW_ID,
                                              STEP_ID,
                                              STEP_SEQUENCE,
                                              ACTION_TYPE,
                                              RUN_STATUS,
                                              STEP_DUE_DATE,
                                              STEP_EXECUTION_DATE,
                                              DATA_SET_QUERY,
                                              CREATED_BY,
                                              CREATION_DATE,
                                              LAST_UPDATED_BY,
                                              LAST_UPDATE_DATE)
                 VALUES (
                           P_PROCESS_RUN_ID,
                           P_FLOW_RUN_ID,
                           I.FLOW_ID,
                           P_STEP_ID,
                           V_STEP_SEQUENCE,
                           I.ACTION_TYPE,
                           'INITIATED',
                             SYSDATE
                           + (NVL (I.DEFERRAL_PERIOD_IN_MINUTES, 0) / 60 / 24),
                           NULL,
                           P_DATA_SET_QUERY,
                           P_USER,
                           SYSDATE,
                           P_USER,
                           SYSDATE)
           RETURNING STEP_RUN_ID
                INTO V_STEP_RUN_ID;

         COMMIT;
      END LOOP;

      IF V_STEP_RUN_ID <> 0
      THEN
         P_STEP_RUN_ID := V_STEP_RUN_ID;
         P_STATUS := 'SUCCESS';
      ELSIF V_STEP_RUN_ID = 0
      THEN
         P_STEP_RUN_ID := V_STEP_RUN_ID;
         P_STATUS := 'Step not found';
      END IF;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END INITIATE_RUNNING_FLOW_STEP;

   PROCEDURE UPDATE_STEP_RUN_STATUS (
      P_STEP_RUN_ID      IN     NUMBER,
      P_RUN_STATUS       IN     VARCHAR2,
      P_STATUS_MESSAGE   IN     VARCHAR2 DEFAULT NULL,
      P_USER             IN     VARCHAR2,
      P_STATUS              OUT VARCHAR2)
   IS
   BEGIN
      UPDATE XXIP_RUNNING_FLOW_STEPS
         SET RUN_STATUS = P_RUN_STATUS,
             STATUS_MESSAGE = P_STATUS_MESSAGE,
             LAST_UPDATED_BY = P_USER,
             LAST_UPDATE_DATE = SYSDATE
       WHERE STEP_RUN_ID = P_STEP_RUN_ID;

      COMMIT;
      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END UPDATE_STEP_RUN_STATUS;

   PROCEDURE RUN_PROCESS (P_PROCESS_ID       IN     NUMBER,
                          P_RUN_MODE         IN     VARCHAR2,
                          P_USER             IN     VARCHAR2,
                          P_PROCESS_RUN_ID      OUT NUMBER,
                          P_STATUS              OUT VARCHAR2)
   IS
      CURSOR C_RUNNABLE_PROCESS_STEPS
      IS
         SELECT SOURCE_ID,
                SOURCE_NAME,
                PROCESS_ID,
                PROCESS_NAME,
                FLOW_ID,
                FLOW_NAME,
                START_STEP_ID,
                DEFERRAL_PERIOD_IN_MINUTES,
                NEXT_STEP_ID,
                NEXT_STEP_DESC,
                NEXT_STEP_TYPE,
                NEXT_STEP_DEFERRAL
           FROM XXIP_RUNNABLE_FLOW_STEPS
          WHERE PROCESS_ID = P_PROCESS_ID;

      V_PROCESS_RUN_ID   NUMBER := 0;
      V_FLOW_RUN_ID      NUMBER := 0;
      V_STEP_RUN_ID      NUMBER := 0;
      V_STATUS           VARCHAR2 (32000) := NULL;
   BEGIN
      FOR I IN C_RUNNABLE_PROCESS_STEPS
      LOOP
         INITIATE_PROCESS_RUN (P_PROCESS_ID       => I.PROCESS_ID,
                               P_RUN_MODE         => P_RUN_MODE,
                               P_USER             => P_USER,
                               P_PROCESS_RUN_ID   => V_PROCESS_RUN_ID,
                               P_STATUS           => V_STATUS);

         IF V_STATUS = 'SUCCESS'
         THEN
            INITIATE_FLOW_RUN (P_PROCESS_RUN_ID   => V_PROCESS_RUN_ID,
                               P_FLOW_ID          => I.FLOW_ID,
                               P_USER             => P_USER,
                               P_FLOW_RUN_ID      => V_FLOW_RUN_ID,
                               P_STATUS           => V_STATUS);



            IF V_STATUS = 'SUCCESS'
            THEN
               INITIATE_RUNNING_FLOW_STEP (
                  P_PROCESS_RUN_ID   => V_PROCESS_RUN_ID,
                  P_FLOW_RUN_ID      => V_FLOW_RUN_ID,
                  P_STEP_ID          => I.START_STEP_ID,
                  P_USER             => P_USER,
                  P_STEP_RUN_ID      => V_STEP_RUN_ID,
                  P_STATUS           => V_STATUS);

               IF V_STATUS = 'SUCCESS'
               THEN
                  EXECUTE_STEP_RUN (P_STEP_RUN_ID   => V_STEP_RUN_ID,
                                    P_USER          => P_USER,
                                    P_STATUS        => V_STATUS);
               END IF;
            END IF;
         END IF;
      END LOOP;

      P_PROCESS_RUN_ID := V_PROCESS_RUN_ID;
      P_STATUS :=
         NVL (V_STATUS, 'There are no runnable steps for this process');
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END RUN_PROCESS;

   PROCEDURE PROGRESS_PROCESS_RUN (P_PROCESS_RUN_ID   IN     NUMBER,
                                   P_USER             IN     VARCHAR2,
                                   P_STATUS              OUT VARCHAR2)
   IS
      CURSOR C_NEXT_STEPS
      IS
         SELECT SRR.STEP_RUN_RESULT_ID,
                SRR.STEP_RUN_ID,
                RFS.STEP_ID CURRENT_STEP_ID,
                RFS.PROCESS_RUN_ID,
                RFS.FLOW_RUN_ID CURRENT_FLOW_RUN_ID,
                RFS.FLOW_ID CURRENT_FLOW_ID,
                PFS.STEP_ID NEXT_STEP_ID,
                PFS.FLOW_ID NEXT_FLOW_ID,
                SRR.DATA_SET_QUERY,
                SRR.NEXT_STEP_DUE_DATE
           FROM XXIP_STEP_RUN_RESULTS SRR,
                XXIP_RUNNING_FLOW_STEPS RFS,
                XXIP_PROCESS_FLOW_STEPS PFS,
                XXIP_PROCESS_RUNS PPR
          WHERE     SRR.STEP_RUN_ID = RFS.STEP_RUN_ID
                AND RFS.PROCESS_RUN_ID = PPR.PROCESS_RUN_ID
                AND PPR.PROCESS_RUN_ID = P_PROCESS_RUN_ID
                AND PPR.RUN_STATUS = 'RUNNING'
                AND SRR.NEXT_STEP_ID = PFS.STEP_ID
                AND SRR.TRANSITION_STATUS = 'PENDING';

      V_FLOW_RUN_ID   NUMBER := 0;
      V_STATUS        VARCHAR2 (32000) := NULL;
      V_STEP_RUN_ID   NUMBER := 0;
   BEGIN
      FOR I IN C_NEXT_STEPS
      LOOP
         V_FLOW_RUN_ID := 0;

         IF I.CURRENT_FLOW_ID = I.NEXT_FLOW_ID
         THEN
            V_FLOW_RUN_ID := I.CURRENT_FLOW_RUN_ID;
         ELSIF I.CURRENT_FLOW_ID <> I.NEXT_FLOW_ID
         THEN
            INITIATE_FLOW_RUN (P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
                               P_FLOW_ID          => I.NEXT_FLOW_ID,
                               P_USER             => P_USER,
                               P_FLOW_RUN_ID      => V_FLOW_RUN_ID,
                               P_STATUS           => V_STATUS);
         END IF;

         IF NVL (V_STATUS, 'SUCCESS') = 'SUCCESS'
         THEN
            INITIATE_RUNNING_FLOW_STEP (
               P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
               P_FLOW_RUN_ID      => V_FLOW_RUN_ID,
               P_STEP_ID          => I.NEXT_STEP_ID,
               P_DATA_SET_QUERY   => I.DATA_SET_QUERY,
               P_USER             => P_USER,
               P_STEP_RUN_ID      => V_STEP_RUN_ID,
               P_STATUS           => V_STATUS);

            IF V_STATUS = 'SUCCESS'
            THEN
               UPDATE XXIP_STEP_RUN_RESULTS
                  SET TRANSITION_STATUS = 'COMPLETED'
                WHERE STEP_RUN_RESULT_ID = I.STEP_RUN_RESULT_ID;

               COMMIT;
               EXECUTE_STEP_RUN (P_STEP_RUN_ID   => V_STEP_RUN_ID,
                                 P_USER          => P_USER,
                                 P_STATUS        => V_STATUS);
            END IF;
         END IF;
      END LOOP;

      P_STATUS := V_STATUS;
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END PROGRESS_PROCESS_RUN;

   PROCEDURE EXECUTE_STEP_RUN (P_STEP_RUN_ID   IN     NUMBER,
                               P_USER          IN     VARCHAR2,
                               P_STATUS           OUT VARCHAR2)
   IS
      CURSOR C_STEP_DETAILS
      IS
         SELECT RFS.PROCESS_RUN_ID,
                RFS.FLOW_RUN_ID,
                RFS.STEP_ID,
                RFS.ACTION_TYPE,
                RFS.STEP_DUE_DATE,
                IPR.RUN_MODE,
                RFS.STEP_RUN_ID
           FROM XXIP_RUNNING_FLOW_STEPS RFS, XXIP_PROCESS_RUNS IPR
          WHERE     RFS.STEP_RUN_ID = P_STEP_RUN_ID
                AND RFS.PROCESS_RUN_ID = IPR.PROCESS_RUN_ID;

      V_RUN_STATUS    VARCHAR2 (255) := NULL;
      V_STATUS        VARCHAR2 (32000) := NULL;
      V_STATUS2       VARCHAR2 (32000) := NULL;
      V_STEP_RESULT   VARCHAR2 (32000) := NULL;
   BEGIN
      FOR I IN C_STEP_DETAILS
      LOOP
         IF NVL (I.STEP_DUE_DATE, TO_DATE ('31/12/4712', 'DD/MM/RRRR')) <=
               SYSDATE
         THEN
            V_RUN_STATUS := 'RUNNING';
         ELSIF NVL (I.STEP_DUE_DATE, TO_DATE ('31/12/4712', 'DD/MM/RRRR')) >
                  SYSDATE
         THEN
            V_RUN_STATUS := 'SCHEDULED';
         END IF;

         UPDATE_STEP_RUN_STATUS (P_STEP_RUN_ID   => P_STEP_RUN_ID,
                                 P_RUN_STATUS    => V_RUN_STATUS,
                                 P_USER          => P_USER,
                                 P_STATUS        => V_STATUS);


         IF V_STATUS = 'SUCCESS'
         THEN
            UPDATE_FLOW_RUN_STATUS (P_FLOW_RUN_ID   => I.FLOW_RUN_ID,
                                    P_RUN_STATUS    => 'RUNNING',
                                    P_USER          => P_USER,
                                    P_STATUS        => V_STATUS);

            IF V_STATUS = 'SUCCESS'
            THEN
               UPDATE_PROCESS_RUN_STATUS (
                  P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
                  P_RUN_STATUS       => 'RUNNING',
                  P_USER             => P_USER,
                  P_STATUS           => V_STATUS);

               IF V_STATUS = 'SUCCESS'
               THEN
                  IF V_RUN_STATUS = 'RUNNING'
                  THEN
                     IF I.ACTION_TYPE = 'EXECUTE'
                     THEN
                        XXIP_EXECUTION_RULES_PKG.EXECUTE_STEP_RUN (
                           P_STEP_RUN_ID     => P_STEP_RUN_ID,
                           P_STEP_ID         => I.STEP_ID,
                           P_USER            => P_USER,
                           P_SCRIPT_RETURN   => V_STEP_RESULT,
                           P_STATUS          => V_STATUS);
                     ELSIF I.ACTION_TYPE = 'VALIDATE'
                     THEN
                        XXIP_VALIDATION_RULES_PKG.EXECUTE_STEP_RUN (
                           P_STEP_RUN_ID   => P_STEP_RUN_ID,
                           P_STEP_ID       => I.STEP_ID,
                           P_USER          => P_USER,
                           P_STEP_RESULT   => V_STEP_RESULT,
                           P_STATUS        => V_STATUS);
                     ELSIF I.ACTION_TYPE = 'MAP'
                     THEN
                        XXIP_MAPPING_RULES_PKG.EXECUTE_STEP_RUN (
                           P_STEP_RUN_ID   => P_STEP_RUN_ID,
                           P_STEP_ID       => I.STEP_ID,
                           P_USER          => P_USER,
                           P_STEP_RESULT   => V_STEP_RESULT,
                           P_STATUS        => V_STATUS);
                     ELSIF I.ACTION_TYPE = 'AGGREGATE'
                     THEN
                        XXIP_AGGREGATION_RULES_PKG.EXECUTE_STEP_RUN (
                           P_STEP_RUN_ID   => P_STEP_RUN_ID,
                           P_STEP_ID       => I.STEP_ID,
                           P_USER          => P_USER,
                           P_STEP_RESULT   => V_STEP_RESULT,
                           P_STATUS        => V_STATUS);
                     ELSIF I.ACTION_TYPE = 'INTERFACE'
                     THEN
                        XXIP_INTERFACING_RULES_PKG.EXECUTE_STEP_RUN (
                           P_STEP_RUN_ID   => P_STEP_RUN_ID,
                           P_STEP_ID       => I.STEP_ID,
                           P_USER          => P_USER,
                           P_STEP_RESULT   => V_STEP_RESULT,
                           P_STATUS        => V_STATUS);
                     ELSIF I.ACTION_TYPE = 'END'
                     THEN
                        EXECUTE_END_STEP (P_STEP_RUN_ID   => P_STEP_RUN_ID,
                                          P_STEP_ID       => I.STEP_ID,
                                          P_USER          => P_USER,
                                          P_STEP_RESULT   => V_STEP_RESULT,
                                          P_STATUS        => V_STATUS);
                     END IF;


                     UPDATE XXIP_RUNNING_FLOW_STEPS
                        SET STEP_EXECUTION_DATE = SYSDATE
                      WHERE STEP_RUN_ID = I.STEP_RUN_ID;

                     COMMIT;

                                                 IF V_STATUS <> 'SUCCESS'
                                                 THEN
                                                     UPDATE_FLOW_RUN_STATUS (
                                                         P_FLOW_RUN_ID      => I.FLOW_RUN_ID,
                                                         P_RUN_STATUS       => 'ERROR',
                                                         P_STATUS_MESSAGE   => V_STATUS,
                                                         P_USER             => P_USER,
                                                         P_STATUS           => V_STATUS2);
                     
                                                     UPDATE_PROCESS_RUN_STATUS (
                                                         P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
                                                         P_RUN_STATUS       => 'ERROR',
                                                         P_STATUS_MESSAGE   => V_STATUS,
                                                         P_USER             => P_USER,
                                                         P_STATUS           => V_STATUS2);
                                                 END IF;

                     UPDATE_STEP_RUN_STATUS (
                        P_STEP_RUN_ID      => I.STEP_RUN_ID,
                        P_RUN_STATUS       => CASE
                                                WHEN V_STATUS = 'SUCCESS'
                                                THEN
                                                   'COMPLETED'
                                                ELSE
                                                   'ERROR'
                                             END,
                        P_STATUS_MESSAGE   => CASE
                                                WHEN V_STATUS = 'SUCCESS'
                                                THEN
                                                   NULL
                                                ELSE
                                                   V_STEP_RESULT
                                             END,
                        P_USER             => P_USER,
                        P_STATUS           => V_STATUS2);


                     IF I.ACTION_TYPE NOT IN ('END')
                     THEN
                        PREPARE_STEP_RUN_RESULTS (
                           P_STEP_RUN_ID   => P_STEP_RUN_ID,
                           P_USER          => P_USER,
                           P_STATUS        => V_STATUS);


                           IF I.RUN_MODE = 'RUN'
                           THEN
                              PROGRESS_PROCESS_RUN (
                                 P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
                                 P_USER             => P_USER,
                                 P_STATUS           => V_STATUS);
                           END IF;
                     END IF;
                  ELSIF V_RUN_STATUS = 'SCHEDULED'
                  THEN
                     /*Schedule a job to call EXECUTE_STEP_RUN on step due date*/
                     DBMS_SCHEDULER.CREATE_JOB (
                        JOB_NAME     =>    NVL (
                                              SYS_CONTEXT ('USERENV',
                                                           'CURRENT_USER'),
                                              USER)
                                        || '.XXIP_STEPRUNID'
                                        || P_STEP_RUN_ID,
                        JOB_ACTION   =>    'BEGIN '
                                        || NVL (
                                              SYS_CONTEXT ('USERENV',
                                                           'CURRENT_USER'),
                                              USER)
                                        || '.XXIP_RUNTIME_ENGINE_PKG.EXECUTE_SCHEDULED_STEP_RUN (P_STEP_RUN_ID => '
                                        || P_STEP_RUN_ID
                                        || ', P_USER => '''
                                        || P_USER
                                        || '''); END;',
                        JOB_TYPE     => 'PLSQL_BLOCK',
                        START_DATE   => I.STEP_DUE_DATE,
                        ENABLED      => TRUE,
                        AUTO_DROP    => TRUE);
                     NULL;
                  END IF;
               END IF;
            END IF;
         END IF;
      END LOOP;

      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END EXECUTE_STEP_RUN;

   PROCEDURE EXECUTE_SCHEDULED_STEP_RUN (P_STEP_RUN_ID   IN NUMBER,
                                         P_USER          IN VARCHAR2)
   IS
      V_STATUS   VARCHAR2 (32000) := NULL;
   BEGIN
      EXECUTE_STEP_RUN (P_STEP_RUN_ID   => P_STEP_RUN_ID,
                        P_USER          => P_USER,
                        P_STATUS        => V_STATUS);
   END EXECUTE_SCHEDULED_STEP_RUN;

   PROCEDURE PREPARE_STEP_RUN_RESULTS (P_STEP_RUN_ID   IN     NUMBER,
                                       P_USER          IN     VARCHAR2,
                                       P_STATUS           OUT VARCHAR2)
   IS
      CURSOR C_STEP_DETAILS
      IS
         SELECT RFS.STEP_ID,
                FST.RETURN_STATUS,
                RFS.ACTION_TYPE,
                FST.TO_STEP_ID,
                PFS.DEFERRAL_PERIOD_IN_MINUTES
           FROM XXIP_RUNNING_FLOW_STEPS RFS,
                XXIP_FLOW_STEP_TRANSITIONS FST,
                XXIP_PROCESS_FLOW_STEPS PFS
          WHERE     RFS.STEP_RUN_ID = P_STEP_RUN_ID
                AND RFS.STEP_ID = FST.STEP_ID
                AND FST.TO_STEP_ID = PFS.STEP_ID;

      V_DATA_SET_QUERY      VARCHAR2 (4000) := NULL;
      V_TEST_QUERY          VARCHAR2 (32000) := NULL;
      V_TEST_QUERY_RESULT   NUMBER := 0;
   BEGIN
      FOR I IN C_STEP_DETAILS
      LOOP
         V_DATA_SET_QUERY := NULL;
         V_TEST_QUERY := NULL;
         V_TEST_QUERY_RESULT := NULL;
         /*build data set query*/
         /*insert run results where data set queries cannot be constructed*/
         /*check if data set query returns at least one row*/
         /*insert run result for data sets with rows only*/

         V_DATA_SET_QUERY :=
            BUILD_DATA_SET_QUERY (P_FROM_STEP_ID    => I.STEP_ID,
                                  P_TO_STEP_ID      => I.TO_STEP_ID,
                                  P_RETURN_STATUS   => I.RETURN_STATUS);

         V_TEST_QUERY :=
               'SELECT 1 FROM XXIP_STEP_RUN_RESULTS_TMP WHERE STEP_RUN_ID = '
            || P_STEP_RUN_ID
            || ' AND RUN_RESULT = '''
            || I.RETURN_STATUS
            || ''' AND ROWNUM = 1';

         BEGIN
            EXECUTE IMMEDIATE V_TEST_QUERY INTO V_TEST_QUERY_RESULT;
         EXCEPTION
            WHEN NO_DATA_FOUND
            THEN
               V_TEST_QUERY_RESULT := 0;
            WHEN OTHERS
            THEN
               V_TEST_QUERY_RESULT := 0;
         END;

         IF V_TEST_QUERY_RESULT <> 0 OR I.ACTION_TYPE = 'START'
         THEN
            INSERT INTO XXIP_STEP_RUN_RESULTS (STEP_RUN_ID,
                                               RUN_RESULT,
                                               DATA_SET_QUERY,
                                               NEXT_STEP_ID,
                                               NEXT_STEP_DUE_DATE,
                                               TRANSITION_STATUS,
                                               CREATED_BY,
                                               CREATION_DATE,
                                               LAST_UPDATED_BY,
                                               LAST_UPDATE_DATE)
                    VALUES (
                              P_STEP_RUN_ID,
                              I.RETURN_STATUS,
                              V_DATA_SET_QUERY,
                              I.TO_STEP_ID,
                              (  SYSDATE
                               + (I.DEFERRAL_PERIOD_IN_MINUTES / 60 / 24)),
                              'PENDING',
                              P_USER,
                              SYSDATE,
                              P_USER,
                              SYSDATE);

            COMMIT;

            IF V_TEST_QUERY_RESULT <> 0
            THEN
               --               DELETE FROM XXIP_STEP_RUN_RESULTS_TMP
               --                     WHERE     STEP_RUN_ID = P_STEP_RUN_ID
               --                           AND RUN_RESULT = '''' || I.RETURN_STATUS || '''';

               COMMIT;
            END IF;
         END IF;
      END LOOP;

      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END PREPARE_STEP_RUN_RESULTS;

   FUNCTION BUILD_DATA_SET_QUERY (P_FROM_STEP_ID     NUMBER,
                                  P_TO_STEP_ID       NUMBER,
                                  P_RETURN_STATUS    VARCHAR2)
      RETURN VARCHAR2
   IS
      V_FROM_STEP_DETAILS   XXIP_STEP_DATA_CONTROL_V%ROWTYPE;
      V_TO_STEP_DETAILS     XXIP_STEP_DATA_CONTROL_V%ROWTYPE;
      V_DATA_SET_QUERY      VARCHAR2 (4000) := NULL;
   BEGIN
      BEGIN
         SELECT *
           INTO V_FROM_STEP_DETAILS
           FROM XXIP_STEP_DATA_CONTROL_V
          WHERE STEP_ID = P_FROM_STEP_ID;
      EXCEPTION
         WHEN NO_DATA_FOUND
         THEN
            V_FROM_STEP_DETAILS.STAGE_TABLE_NAME := NULL;
      END;

      BEGIN
         SELECT *
           INTO V_TO_STEP_DETAILS
           FROM XXIP_STEP_DATA_CONTROL_V
          WHERE STEP_ID = P_TO_STEP_ID;
      EXCEPTION
         WHEN NO_DATA_FOUND
         THEN
            V_TO_STEP_DETAILS.STAGE_TABLE_NAME := NULL;
      END;

      IF NVL (V_TO_STEP_DETAILS.STAGE_TABLE_NAME,
              V_FROM_STEP_DETAILS.STAGE_TABLE_NAME)
            IS NOT NULL
      THEN
         V_DATA_SET_QUERY :=
               'SELECT IP_RECORD_ID FROM '
            || NVL (V_TO_STEP_DETAILS.STAGE_TABLE_NAME,
                    V_FROM_STEP_DETAILS.STAGE_TABLE_NAME);
      END IF;

      IF V_DATA_SET_QUERY IS NOT NULL
      THEN
         IF NVL (V_TO_STEP_DETAILS.STAGE_TABLE_NAME,
                 NVL (V_FROM_STEP_DETAILS.STAGE_TABLE_NAME, 'X')) =
               NVL (V_FROM_STEP_DETAILS.STAGE_TABLE_NAME, 'X')
         THEN
            IF NVL (V_FROM_STEP_DETAILS.STATUS_COLUMN_NAME, 'X') <> 'X'
            THEN
               V_DATA_SET_QUERY :=
                     V_DATA_SET_QUERY
                  || ' WHERE '
                  || V_FROM_STEP_DETAILS.STATUS_COLUMN_NAME
                  || ' = '''
                  || P_RETURN_STATUS
                  || '''';
            END IF;
         END IF;
      END IF;

      RETURN V_DATA_SET_QUERY;
   END BUILD_DATA_SET_QUERY;

   PROCEDURE EXECUTE_END_STEP (P_STEP_RUN_ID   IN     NUMBER,
                               P_STEP_ID       IN     NUMBER,
                               P_USER          IN     VARCHAR2,
                               P_STEP_RESULT      OUT VARCHAR2,
                               P_STATUS           OUT VARCHAR2)
   IS
      CURSOR C_STEP_DETAILS
      IS
         SELECT PROCESS_RUN_ID, FLOW_RUN_ID
           FROM XXIP_RUNNING_FLOW_STEPS
          WHERE STEP_RUN_ID = P_STEP_RUN_ID;

      V_OTHER_RUNNING_STEPS_FLAG   NUMBER := 0;
      V_OTHER_RUNNING_FLOWS_FLAG   NUMBER := 0;
      V_STATUS                     VARCHAR2 (32000) := NULL;
   BEGIN
      FOR I IN C_STEP_DETAILS
      LOOP
         BEGIN
            SELECT NVL (COUNT (STEP_RUN_ID), 0) RUNNING_STEPS_COUNT
              INTO V_OTHER_RUNNING_STEPS_FLAG
              FROM XXIP_RUNNING_FLOW_STEPS
             WHERE     FLOW_RUN_ID = I.FLOW_RUN_ID
                   AND UPPER(RUN_STATUS) NOT IN ('COMPLETED' , 'ERROR')
                   AND STEP_RUN_ID <> P_STEP_RUN_ID;
         EXCEPTION
            WHEN OTHERS
            THEN
               V_OTHER_RUNNING_STEPS_FLAG := 0;
         END;

                     IF V_OTHER_RUNNING_STEPS_FLAG = 0
                     THEN
         UPDATE_FLOW_RUN_STATUS (P_FLOW_RUN_ID   => I.FLOW_RUN_ID,
                                 P_RUN_STATUS    => 'COMPLETED',
                                 P_USER          => P_USER,
                                 P_STATUS        => V_STATUS);
         COMMIT;

                     END IF;

         BEGIN
            SELECT NVL (COUNT (FLOW_RUN_ID), 0)
              INTO V_OTHER_RUNNING_FLOWS_FLAG
              FROM XXIP_RUNNING_FLOWS
             WHERE     PROCESS_RUN_ID = I.PROCESS_RUN_ID
                   AND RUN_STATUS <> 'COMPLETED';
         EXCEPTION
            WHEN OTHERS
            THEN
               V_OTHER_RUNNING_FLOWS_FLAG := 0;
         END;

                     IF V_OTHER_RUNNING_FLOWS_FLAG = 0
                     THEN
         UPDATE_PROCESS_RUN_STATUS (P_PROCESS_RUN_ID   => I.PROCESS_RUN_ID,
                                    P_RUN_STATUS       => 'COMPLETED',
                                    P_USER             => P_USER,
                                    P_STATUS           => V_STATUS);
         COMMIT;
                  END IF;
      END LOOP;

      P_STEP_RESULT := NULL;
      P_STATUS := NVL (V_STATUS, 'SUCCESS');
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END EXECUTE_END_STEP;

   PROCEDURE PURGE_PROCESS_HISTORY (P_PROCESS_RUN_ID   IN     NUMBER,
                                    P_STATUS              OUT VARCHAR2)
   IS
      CURSOR C_SOURCE_STAGES
      IS
         SELECT SST.TABLE_NAME,
                NVL (SST.SYSTEM_TABLE_FLAG, 'N') SYSTEM_TABLE_FLAG
           FROM XXIP_SOURCE_STAGE_TABLES SST,
                XXIP_SOURCE_PROCESSES ISP,
                XXIP_PROCESS_RUNS IPR
          WHERE     IPR.PROCESS_RUN_ID = P_PROCESS_RUN_ID
                AND ISP.PROCESS_ID = IPR.PROCESS_ID
                AND ISP.SOURCE_ID = SST.SOURCE_ID;

      CURSOR C_SYSTEM_STAGE_ATTRIBUTES (
         P_TABLE_NAME    VARCHAR2)
      IS
         SELECT STAT.ATTRIBUTE_NAME
           FROM XXIP_SOURCE_STAGE_TABLES SST,
                XXIP_SOURCE_PROCESSES ISP,
                XXIP_STAGE_TABLE_ATTRIBUTES STAT,
                XXIP_PROCESS_RUNS IPR
          WHERE     IPR.PROCESS_RUN_ID = P_PROCESS_RUN_ID
                AND ISP.PROCESS_ID = IPR.PROCESS_ID
                AND ISP.SOURCE_ID = SST.SOURCE_ID
                AND NVL (SST.SYSTEM_TABLE_FLAG, 'N') = 'N'
                AND SST.TABLE_NAME = P_TABLE_NAME
                AND SST.TABLE_ID = STAT.TABLE_ID
                AND NVL (STAT.SYSTEM_GENERATED_FLAG, 'N') = 'Y'
                AND STAT.ATTRIBUTE_NAME <> 'IP_RECORD_ID';

      V_STATEMENT   VARCHAR2 (4000) := NULL;
   BEGIN
      FOR I IN C_SOURCE_STAGES
      LOOP
         IF I.SYSTEM_TABLE_FLAG = 'Y'
         THEN
            EXECUTE IMMEDIATE 'TRUNCATE TABLE ' || I.TABLE_NAME;
         ELSIF I.SYSTEM_TABLE_FLAG = 'N'
         THEN
            V_STATEMENT := NULL;

            FOR J IN C_SYSTEM_STAGE_ATTRIBUTES (I.TABLE_NAME)
            LOOP
               V_STATEMENT :=
                  V_STATEMENT || ',' || J.ATTRIBUTE_NAME || ' = NULL';
            END LOOP;

            V_STATEMENT := SUBSTR (V_STATEMENT, 2);
            V_STATEMENT := 'UPDATE ' || I.TABLE_NAME || ' SET ' || V_STATEMENT;

            EXECUTE IMMEDIATE V_STATEMENT;

            COMMIT;
         END IF;
      END LOOP;

      EXECUTE IMMEDIATE
            'DELETE FROM XXIP_STEP_RUN_RESULTS WHERE STEP_RUN_ID IN (SELECT STEP_RUN_ID FROM XXIP_RUNNING_FLOW_STEPS WHERE PROCESS_RUN_ID = '
         || P_PROCESS_RUN_ID
         || ')';

      EXECUTE IMMEDIATE
            'DELETE FROM XXIP_RUNNING_FLOW_STEPS WHERE PROCESS_RUN_ID = '
         || P_PROCESS_RUN_ID;

      EXECUTE IMMEDIATE
            'DELETE FROM XXIP_RUNNING_FLOWS WHERE PROCESS_RUN_ID = '
         || P_PROCESS_RUN_ID;

      EXECUTE IMMEDIATE
            'DELETE FROM XXIP_PROCESS_RUNS WHERE PROCESS_RUN_ID = '
         || P_PROCESS_RUN_ID;

      EXECUTE IMMEDIATE
            'DELETE FROM XXIP_BATCH_SCRIPT_RUN_JOBS WHERE PROCESS_RUN_ID = '
         || P_PROCESS_RUN_ID;

      EXECUTE IMMEDIATE 'TRUNCATE TABLE XXIP_DEBUG_LOG';

      P_STATUS := 'SUCCESS';
   EXCEPTION
      WHEN OTHERS
      THEN
         P_STATUS :=
               DBMS_UTILITY.FORMAT_ERROR_STACK
            || ' - '
            || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
   END PURGE_PROCESS_HISTORY;
END XXIP_RUNTIME_ENGINE_PKG;
/
