/* Formatted on 6/23/2026 2:26:37 AM (QP5 v5.391) */
CREATE OR REPLACE FORCE VIEW APPS.XXLA_ACC_LINES_EXPORT_V
(
    LEASE_NUMBER,
    SITE_ID,
    IBR_RATE,
    LEASE_TYPE,
    CURRENT_LEASE_STATUS,
    VERSION_TYPE,
    LAST_VERSION_STATUS,
    LEASE_SOURCE,
    LEASE_NAME,
    LEASE_START_DATE,
    LEASE_END_DATE,
    ACCOUNTING_CLASSIFICATION,
    LA_STATUS,
    HEIGHT,
    CONSTRUCTION_TYPE,
    LOCATION_TYPE,
    PAYMENT_NUMBER,
    LM_PAYMENT_STATUS,
    LA_PAYMENT_STATUS,
    PAYMENT_PURPOSE,
    PAYMENT_DATE,
    ORIGINAL_PAYMENT_AMOUNT,
    AP_INVOICE_NUM,
    ACCUMULATED_AMORTIZATION_ACT,
    ACCUMULATED_AMORTIZATION_AMT,
    AMORTIZATION_ACT,
    AMORTIZATION_AMT,
    AP_CLEARING_ACT,
    AP_CLEARING_AMT,
    INTEREST_EXPENSE_ACT,
    INTEREST_EXPENSE_AMT,
    LEASE_LIABILITY_ACT,
    LEASE_LIABILITY_AMT,
    LONG_TERM_RECLASS_ACT,
    LONG_TERM_RECLASS_AMT,
    OPERATING_EXPENSE_ACT,
    OPERATING_EXPENSE_AMT,
    RESERVE_ACT_ORIG,
    RESERVE_AMT_ORIG,
    RESERVE_ACT,
    RESERVE_AMT,
    RIGHT_OF_USE_ACT,
    RIGHT_OF_USE_AMT,
    SHORT_TERM_RECLASS_ACT,
    SHORT_TERM_RECLASS_AMT,
    NON_FOC_DR_RESERVE_ACT,
    NON_FOC_DR_RESERVE_AMT,
    NON_FOC_CR_ROU_ACT,
    NON_FOC_CR_ROU_AMT,
    NON_FOC_DR_ACC_DEP_ACT1,
    NON_FOC_DR_ACC_DEP_AMT1,
    NON_FOC_CR_DEP_EXP_ACT1,
    NON_FOC_CR_DEP_EXP_AMT1,
    NON_FOC_DR_ACC_DEP_ACT2,
    NON_FOC_DR_ACC_DEP_AMT2,
    NON_FOC_CR_DEP_EXP_ACT2,
    NON_FOC_CR_DEP_EXP_AMT2,
    FOC_DR_RESERVE_ACT,
    FOC_DR_RESERVE_AMT,
    FOC_CR_ROU_ACT,
    FOC_CR_ROU_AMT,
    FOC_DR_ACC_DEP_ACT,
    FOC_DR_ACC_DEP_AMT,
    FOC_CR_DEP_EXP_ACT,
    FOC_CR_DEP_EXP_AMT,
    FOC_CR_GAIN_ACT,
    FOC_CR_GAIN_AMT,
    SUPPLIER_NAME_EN,
    SUPPLIER_NAME_AR,
    FREQUENCY,
    LAST_LEASE_START_DATE,
    LM_SUPPLIER_ID,
    LEASE_PAYMENT_ID
)
BEQUEATH DEFINER
AS
    SELECT LEASE_NUMBER,
           SITE_ID,
           IBR_RATE,
           LEASE_TYPE,
           CURRENT_LEASE_STATUS,
           VERSION_TYPE,
           LAST_VERSION_STATUS,
           LAST_LEASE_STATUS          LEASE_SOURCE,
           LEASE_NAME,
           LEASE_START_DATE,
           LEASE_END_DATE,
           ACCOUNTING_CLASSIFICATION,
           LA_STATUS,
           HEIGHT,
           CONSTRUCTION_TYPE,
           LOCATION_TYPE,
           PAYMENT_NUMBER,
           LM_PAYMENT_STATUS,
           LA_PAYMENT_STATUS,
           PAYMENT_PURPOSE,
           PAYMENT_DATE,
           ORIGINAL_PAYMENT_AMOUNT,
           AP_INVOICE_NUM,
           ACCUMULATED_AMORTIZATION_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   ACCUMULATED_AMORTIZATION_AMT
           END                        ACCUMULATED_AMORTIZATION_AMT,
           AMORTIZATION_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   AMORTIZATION_AMT
           END                        AMORTIZATION_AMT,
           AP_CLEARING_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   AP_CLEARING_AMT
           END                        AP_CLEARING_AMT,
           INTEREST_EXPENSE_ACT,
           INTEREST_EXPENSE_AMT,
           LEASE_LIABILITY_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   LEASE_LIABILITY_AMT
           END                        LEASE_LIABILITY_AMT,
           LONG_TERM_RECLASS_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   LONG_TERM_RECLASS_AMT
           END                        LONG_TERM_RECLASS_AMT,
           OPERATING_EXPENSE_ACT,
           OPERATING_EXPENSE_AMT,
           RESERVE_ACT                RESERVE_ACT_ORIG,
           RESERVE_AMT                RESERVE_AMT_ORIG,
           PREVIOUS_RESERVE_ACT       RESERVE_ACT,
           PREVIOUS_RESERVE_AMOUNT    RESERVE_AMT,
           RIGHT_OF_USE_ACT,
           RIGHT_OF_USE_AMT,
           SHORT_TERM_RECLASS_ACT,
           CASE
               WHEN TRUNC (PAYMENT_DATE) >
                    TRUNC (LAST_DAY (ADD_MONTHS (SYSDATE, -1)))
               THEN
                   0
               ELSE
                   SHORT_TERM_RECLASS_AMT
           END                        SHORT_TERM_RECLASS_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   PREVIOUS_RESERVE_ACT
               ELSE
                   NULL
           END                        NON_FOC_DR_RESERVE_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ABS (PREVIOUS_RESERVE_AMOUNT)
               ELSE
                   NULL
           END                        NON_FOC_DR_RESERVE_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   RIGHT_OF_USE_ACT
               ELSE
                   NULL
           END                        NON_FOC_CR_ROU_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ABS (PREVIOUS_RESERVE_AMOUNT)
               ELSE
                   NULL
           END                        NON_FOC_CR_ROU_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ACCUMULATED_AMORTIZATION_ACT
               ELSE
                   NULL
           END                        NON_FOC_DR_ACC_DEP_ACT1,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ADJUSTMENT_AMOUNT
               ELSE
                   NULL
           END                        NON_FOC_DR_ACC_DEP_AMT1,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   AMORTIZATION_ACT
               ELSE
                   NULL
           END                        NON_FOC_CR_DEP_EXP_ACT1,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ADJUSTMENT_AMOUNT
               ELSE
                   NULL
           END                        NON_FOC_CR_DEP_EXP_AMT1,
           CASE
               WHEN     ADJUSTABLE_FLAG = 'Y'
                    AND PREVIOUS_RESERVE_ACT IS NOT NULL
                    AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ACCUMULATED_AMORTIZATION_ACT
               ELSE
                   NULL
           END                        NON_FOC_DR_ACC_DEP_ACT2,
           CASE
               WHEN     ADJUSTABLE_FLAG = 'Y'
                    AND PREVIOUS_RESERVE_ACT IS NOT NULL
                    AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   ABS (ACCUMULATED_AMORTIZATION_AMT)
               ELSE
                   NULL
           END                        NON_FOC_DR_ACC_DEP_AMT2,
           CASE
               WHEN     ADJUSTABLE_FLAG = 'Y'
                    AND PREVIOUS_RESERVE_ACT IS NOT NULL
                    AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   AMORTIZATION_ACT
               ELSE
                   NULL
           END                        NON_FOC_CR_DEP_EXP_ACT2,
           CASE
               WHEN     ADJUSTABLE_FLAG = 'Y'
                    AND PREVIOUS_RESERVE_ACT IS NOT NULL
                    AND ADJUSTMENT_AMOUNT IS NOT NULL
               THEN
                   AMORTIZATION_AMT
               ELSE
                   NULL
           END                        NON_FOC_CR_DEP_EXP_AMT2,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   PREVIOUS_RESERVE_ACT
               ELSE
                   NULL
           END                        FOC_DR_RESERVE_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   ABS (PREVIOUS_RESERVE_AMOUNT)
               ELSE
                   NULL
           END                        FOC_DR_RESERVE_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   RIGHT_OF_USE_ACT
               ELSE
                   NULL
           END                        FOC_CR_ROU_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   RIGHT_OF_USE_AMT
               ELSE
                   NULL
           END                        FOC_CR_ROU_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   ACCUMULATED_AMORTIZATION_ACT
               ELSE
                   NULL
           END                        FOC_DR_ACC_DEP_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   ABS (ACCUMULATED_AMORTIZATION_AMT)
               ELSE
                   NULL
           END                        FOC_DR_ACC_DEP_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   AMORTIZATION_ACT
               ELSE
                   NULL
           END                        FOC_CR_DEP_EXP_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   AMORTIZATION_AMT
               ELSE
                   NULL
           END                        FOC_CR_DEP_EXP_AMT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   GAIN_ACT
               ELSE
                   NULL
           END                        FOC_CR_GAIN_ACT,
           CASE
               WHEN ADJUSTABLE_FLAG = 'Y' AND GAIN_AMOUNT IS NOT NULL
               THEN
                   GAIN_AMOUNT
               ELSE
                   NULL
           END                        FOC_CR_GAIN_AMT,
           SUPPLIER_NAME_EN,
           SUPPLIER_NAME_AR,
           FREQUENCY,
           LAST_LEASE_START_DATE,
           LM_SUPPLIER_ID,
           LEASE_PAYMENT_ID
      FROM (SELECT LLH.LEASE_NUMBER,
                   LOC.SITE_ID,
                   LLH.DISCOUNT_RATE
                       IBR_RATE,
                   DECODE (LLH.DISMANTLING_FLAG,
                           1, 'Rent Lease',
                           'Dismantling Lease')
                       LEASE_TYPE,
                   LOOKUP_VALUE ('Lease Status', LLH.LEASE_STATUS)
                       CURRENT_LEASE_STATUS,
                   CASE
                       WHEN (SELECT 1
                               FROM LM_LEASE_HEADER LLH1
                              WHERE     LLH1.LEASE_NUMBER = LLH.LEASE_NUMBER
                                    AND LLH1.VERSION = LLH.VERSION
                                    AND LLH1.VERSION =
                                        (SELECT MAX (VERSION)
                                           FROM LM_LEASE_HEADER LLH2
                                          WHERE LLH2.LEASE_NUMBER =
                                                LLH.LEASE_NUMBER)) =
                            1
                       THEN
                           'LAST VERSION'
                       ELSE
                           'NOT LAST VERSION'
                   END
                       VERSION_TYPE,
                   (SELECT LOOKUP_VALUE ('Lease Version Status',
                                         LLH1.VERSION_STATUS)
                      FROM LM_LEASE_HEADER LLH1
                     WHERE     LLH1.LEASE_NUMBER = LLH.LEASE_NUMBER
                           AND LLH1.VERSION =
                               (SELECT MAX (VERSION)
                                  FROM LM_LEASE_HEADER LLH2
                                 WHERE LLH2.LEASE_NUMBER = LLH.LEASE_NUMBER))
                       LAST_VERSION_STATUS,
                   (SELECT LOOKUP_VALUE ('Lease Status', LLH1.LEASE_STATUS)
                      FROM LM_LEASE_HEADER LLH1
                     WHERE     LLH1.LEASE_NUMBER = LLH.LEASE_NUMBER
                           AND LLH1.VERSION =
                               (SELECT MAX (VERSION)
                                  FROM LM_LEASE_HEADER LLH2
                                 WHERE LLH2.LEASE_NUMBER = LLH.LEASE_NUMBER))
                       LAST_LEASE_STATUS,
                   LLH.HANDOVER_DATE_GREGORIAN
                       LEASE_START_DATE,
                   LLH.LEASE_END_DATE_GREGORIAN
                       LEASE_END_DATE,
                   LOOKUP_VALUE ('Accounting Classification',
                                 LLH.ACCOUNTING_CLASSIFICATION)
                       ACCOUNTING_CLASSIFICATION,
                   LOOKUP_VALUE ('LA Status', LLH.LA_STATUS)
                       LA_STATUS,
                   LOC.HEIGHT,
                   LOOKUP_VALUE ('CONSTRUCTION_TYPE', LOC.CONSTRUCTION_TYPE)
                       CONSTRUCTION_TYPE,
                   LOOKUP_VALUE ('Location Type', LOC.LOCATION_TYPE)
                       LOCATION_TYPE,
                   LPS.PAYMENT_NUMBER_FUSION
                       PAYMENT_NUMBER,
                   LOOKUP_VALUE ('Lease Payment Status', LPS.STATUS)
                       LM_PAYMENT_STATUS,
                   LPS.PAYMENT_STATUS_FUSION
                       LA_PAYMENT_STATUS,
                   LOOKUP_VALUE ('Payment Purpose', LPS.PAYMENT_PURPOSE)
                       PAYMENT_PURPOSE,
                   LPS.PAYMENT_DATE,
                   LPS.ORIGINAL_PAYMENT_AMOUNT,
                   AL.ACCUMULATED_AMORTIZATION_ACT,
                   AL.ACCUMULATED_AMORTIZATION_AMT,
                   AL.AMORTIZATION_ACT,
                   AL.AMORTIZATION_AMT,
                   AL.AP_CLEARING_ACT,
                   AL.AP_CLEARING_AMT,
                   AL.INTEREST_EXPENSE_ACT,
                   AL.INTEREST_EXPENSE_AMT,
                   AL.LEASE_LIABILITY_ACT,
                   AL.LEASE_LIABILITY_AMT,
                   AL.LONG_TERM_RECLASS_ACT,
                   AL.LONG_TERM_RECLASS_AMT,
                   AL.OPERATING_EXPENSE_ACT,
                   AL.OPERATING_EXPENSE_AMT,
                   AL.RESERVE_ACT,
                   AL.RESERVE_AMT,
                   AL.RIGHT_OF_USE_ACT,
                   AL.RIGHT_OF_USE_AMT,
                   AL.SHORT_TERM_RECLASS_ACT,
                   AL.SHORT_TERM_RECLASS_AMT,
                   CASE
                       WHEN (SELECT 1
                               FROM LM_LEASE_HEADER LLH1
                              WHERE     LLH1.LEASE_NUMBER = LLH.LEASE_NUMBER
                                    AND LOOKUP_VALUE ('LA Status',
                                                      LLH1.LA_STATUS) <>
                                        'FOC'
                                    AND LLH1.DISMANTLING_FLAG = 2
                                    AND LLH1.VERSION = 1) =
                            1
                       THEN
                           ADJ.ADJUSTMENT_AMOUNT
                       ELSE
                           NULL
                   END
                       ADJUSTMENT_AMOUNT,
                   CASE
                       WHEN (SELECT 1
                               FROM LM_LEASE_HEADER LLH1
                              WHERE     LLH1.LEASE_NUMBER = LLH.LEASE_NUMBER
                                    AND LOOKUP_VALUE ('LA Status',
                                                      LLH1.LA_STATUS) =
                                        'FOC'
                                    AND LLH1.DISMANTLING_FLAG = 2
                                    AND LLH1.VERSION = 1) =
                            1
                       THEN
                           ADJ.GAIN_AMOUNT
                       ELSE
                           NULL
                   END
                       GAIN_AMOUNT,
                   '01.00.0000.68705.000.0000.0000.LEA.0000.0000.0000'
                       GAIN_ACT,
                   DECODE (ADJ.ADJUSTMENT_AMOUNT, NULL, 'N', 'Y')
                       ADJUSTABLE_FLAG,
                   ADJ.PREVIOUS_RESERVE_AMOUNT,
                   ADJ.RESERVE_ACT
                       PREVIOUS_RESERVE_ACT,
                   CASE
                       WHEN    SUBSTR (SUBSTR (LLH.LEASE_NAME,
                                               1,
                                                 INSTR (LLH.LEASE_NAME,
                                                        '-',
                                                        1,
                                                        1)
                                               - 1),
                                       1,
                                       3) = 'OPM'
                            OR SUBSTR (LLH.LEASE_NAME, 1, 6) = 'NW-OPM'
                       THEN
                           'OPM'
                       ELSE
                           'Non_OPM'
                   END
                       LEASE_SOURCE,
                   LLH.LEASE_NAME,
                   LPS.PAYABLES_INVOICE_NUMBER
                       AP_INVOICE_NUM,
                   SUP.SUPPLIER_NAME_EN,
                   SUP.SUPPLIER_NAME_AR,
                   LOOKUP_VALUE ('Payment Frequency', LLP.FREQUENCY)
                       FREQUENCY,
                   NVL (NVL (LLH.RENEWAL_DATE, LLH.AMENDMENT_DATE_GREGORIAN),
                        LLH.HANDOVER_DATE_GREGORIAN)
                       LAST_LEASE_START_DATE,
                   LPS.LM_SUPPLIER_ID,
                   LPS.LEASE_PAYMENT_ID
              FROM XXLA_ACCOUNTING_LINES           AL,
                   LM_LEASE_PAYMENT_SCHEDULE       LPS,
                   LM_LEASE_PAYMENT                LLP,
                   LM_SUPPLIER_INF                 SUP,
                   LM_LEASE_HEADER                 LLH,
                   LM_LOCATION                     LOC,
                   XXLA_DISMANTLING_ADJUSTMENTS_V  ADJ
             WHERE     LPS.PAYMENT_NUMBER_FUSION = AL.PAYMENT_NUMBER
                   AND LPS.LEASE_HEADER_ID = LLH.ID
                   AND LLH.LOCATION_ID = LOC.LOCATION_ID
                   AND LPS.LEASE_HEADER_ID = LLP.LEASE_HEADER_ID
                   AND LPS.LEASE_PAYMENT_ID = LLP.ID
                   AND LPS.LM_SUPPLIER_ID = SUP.LM_SUPPLIER_INF_ID
                   AND AL.PAYMENT_NUMBER = ADJ.NEXT_PAYMENT_NUMBER_FUSION(+));
