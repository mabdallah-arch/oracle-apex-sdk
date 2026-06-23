/* Formatted on 6/23/2026 1:58:17 AM (QP5 v5.391) */
CREATE OR REPLACE FORCE VIEW APPS.XXIP_RUNNABLE_FLOW_STEPS
(
    SOURCE_ID,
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
)
BEQUEATH DEFINER
AS
    SELECT IIS.SOURCE_ID,
           IIS.SOURCE_NAME,
           ISP.PROCESS_ID,
           ISP.PROCESS_NAME,
           IPF.FLOW_ID,
           IPF.FLOW_NAME,
           IPFS.STEP_ID                        START_STEP_ID,
           IPFS.DEFERRAL_PERIOD_IN_MINUTES,
           FST.TO_STEP_ID                      NEXT_STEP_ID,
              DECODE (
                  IPFS2.ACTION_TYPE,
                  'START', DECODE (IPFS2.INVOKE_ONLY_FLAG,
                                   'N', 'Effective Flow ',
                                   'Invoked Only '),
                  NULL)
           || INITCAP (IPFS2.ACTION_TYPE)
           || ' '
           || DECODE (
                  IPFS2.DEFERRAL_PERIOD_IN_MINUTES,
                  0, 'Immediately',
                  'After ' || IPFS2.DEFERRAL_PERIOD_IN_MINUTES || ' Minutes')
           || ' ('
           || IPFS2.STEP_DESCRIPTION
           || ')'                              NEXT_STEP_DESC,
           IPFS2.ACTION_TYPE                   NEXT_STEP_TYPE,
           IPFS2.DEFERRAL_PERIOD_IN_MINUTES    NEXT_STEP_DEFERRAL
      FROM XXIP_INTEGRATION_SOURCES    IIS,
           XXIP_SOURCE_PROCESSES       ISP,
           XXIP_PROCESS_FLOWS          IPF,
           XXIP_PROCESS_FLOW_STEPS     IPFS,
           XXIP_FLOW_STEP_TRANSITIONS  FST,
           XXIP_PROCESS_FLOW_STEPS     IPFS2
     WHERE     NVL (IIS.ENABLED_FLAG, 'N') = 'Y'
           AND IIS.SOURCE_ID = ISP.SOURCE_ID
           AND NVL (ISP.ENABLED_FLAG, 'N') = 'Y'
           AND ISP.PROCESS_ID = IPF.PROCESS_ID
           AND NVL (IPF.ENABLED_FLAG, 'N') = 'Y'
           AND IPF.FLOW_ID = IPFS.FLOW_ID
           AND IPFS.ACTION_TYPE = 'START'
           AND NVL (IPFS.INVOKE_ONLY_FLAG, 'N') = 'N'
           AND IPFS.STEP_ID = FST.STEP_ID
           AND FST.RETURN_STATUS = 'DEFAULT'
           AND FST.TO_STEP_ID IS NOT NULL
           AND FST.TO_STEP_ID = IPFS2.STEP_ID;
