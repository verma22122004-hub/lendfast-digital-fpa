create database if not exists fpa_lending_business ;
use fpa_lending_business;

-- A1. Monthly disbursal volume and disbursed amount by product
--     KPI: Loan count, disbursed amount, avg loan size per month
SELECT
    DATE_FORMAT(disbursal_date, '%Y-%m') AS month,
    product_id,
    COUNT(loan_id) AS loan_count,
    SUM(loan_amount) AS total_disbursed_amount,
    AVG(loan_amount) AS avg_loan_size
FROM loan_disbursals_historical
WHERE disbursal_date IS NOT NULL
GROUP BY 1, 2
ORDER BY 1, 2;

-- A2. Acquisition funnel conversion rates by channel
--     KPI: CTR, lead rate, app rate, approval rate, disbursal rate, CAC
SELECT
    channel_id,
    SUM(impressions)                                          AS total_impressions,
    SUM(clicks)                                               AS total_clicks,
    SUM(leads)                                                AS total_leads,
    SUM(applications)                                         AS total_applications,
    SUM(approvals)                                            AS total_approvals,
    SUM(disbursals)                                           AS total_disbursals,
    SUM(spend_amount)                                         AS total_spend,
    SUM(new_customers_acquired)                               AS total_new_customers,
    ROUND(100.0 * SUM(clicks)        / NULLIF(SUM(impressions),   0), 2) AS ctr_pct,
    ROUND(100.0 * SUM(leads)         / NULLIF(SUM(clicks),        0), 2) AS lead_rate_pct,
    ROUND(100.0 * SUM(applications)  / NULLIF(SUM(leads),         0), 2) AS app_rate_pct,
    ROUND(100.0 * SUM(approvals)     / NULLIF(SUM(applications),  0), 2) AS approval_rate_pct,
    ROUND(100.0 * SUM(disbursals)    / NULLIF(SUM(approvals),     0), 2) AS disbursal_rate_pct,
    ROUND(SUM(spend_amount) / NULLIF(SUM(new_customers_acquired), 0), 0) AS cac_per_customer
FROM marketing_spend
GROUP BY channel_id
ORDER BY cac_per_customer ASC;

-- A3. Monthly application → disbursal funnel (company-level trend)
--     KPI: Month-on-month funnel health
SELECT
    month,
    SUM(applications)                                              AS applications,
    SUM(approvals)                                                 AS approvals,
    SUM(disbursals)                                                AS disbursals,
    ROUND(100.0 * SUM(approvals)  / NULLIF(SUM(applications), 0), 1) AS approval_rate_pct,
    ROUND(100.0 * SUM(disbursals) / NULLIF(SUM(approvals),    0), 1) AS disbursal_rate_pct,
    ROUND(100.0 * SUM(disbursals) / NULLIF(SUM(applications), 0), 1) AS end_to_end_pct
FROM monthly_actuals_finance
GROUP BY month
ORDER BY month;


-- A4. New vs repeat customer split by month and product
--     KPI: Repeat rate, repeat customer growth — proxy for retention
SELECT
    month,
    product_id,
    SUM(new_customers)                                                    AS new_customers,
    SUM(repeat_customers)                                                 AS repeat_customers,
    SUM(new_customers) + SUM(repeat_customers)                            AS total_customers,
    ROUND(100.0 * SUM(repeat_customers)
          / NULLIF(SUM(new_customers) + SUM(repeat_customers), 0), 1)    AS repeat_rate_pct
FROM monthly_actuals_finance
GROUP BY month, product_id
ORDER BY month, product_id;


-- A5. Loan book movement (opening → disbursal → collection → closing)
--     KPI: Portfolio size, growth rate, AUM trend
SELECT
    month,
    opening_loan_book,
    new_disbursals,
    principal_collected,
    closing_loan_book,
    average_loan_book,
    avg_borrowing_rate_pct,
    ROUND(100.0 * (closing_loan_book - opening_loan_book)
          / NULLIF(opening_loan_book, 0), 1)                    AS book_growth_pct
FROM cost_of_funds
ORDER BY month;


-- ============================================================
-- SECTION B: REVENUE KPIs
-- Business question: Where does our revenue come from,
-- what is our yield, and how is it trending?
-- ============================================================

-- B1. Monthly P&L revenue breakdown by component
--     KPI: Interest income, processing fee, late fee, recovery income, total revenue
SELECT
    month,
    SUM(interest_income)         AS interest_income,
    SUM(processing_fee_income)   AS processing_fee_income,
    SUM(late_fee_income)         AS late_fee_income,
    SUM(recovery_income)         AS recovery_income,
    SUM(total_revenue)           AS total_revenue,
    ROUND(100.0 * SUM(interest_income)
          / NULLIF(SUM(total_revenue), 0), 1)                  AS interest_mix_pct,
    ROUND(100.0 * SUM(processing_fee_income)
          / NULLIF(SUM(total_revenue), 0), 1)                  AS fee_mix_pct
FROM monthly_actuals_finance
GROUP BY month
ORDER BY month;


-- B2. Net interest margin (NIM) by month
--     KPI: NIM = (Interest income - Cost of funds) / Average loan book
SELECT
    a.month,
    SUM(a.interest_income)                                        AS interest_income,
    SUM(a.cost_of_funds)                                          AS cost_of_funds,
    SUM(a.interest_income) - SUM(a.cost_of_funds)                 AS net_interest_income,
    AVG(c.average_loan_book)                                      AS avg_loan_book,
    ROUND(100.0 * (SUM(a.interest_income) - SUM(a.cost_of_funds))
          / NULLIF(AVG(c.average_loan_book), 0), 2)              AS nim_pct
FROM monthly_actuals_finance a
JOIN cost_of_funds c ON a.month = c.month
GROUP BY a.month
ORDER BY a.month;


-- B3. Revenue by product — which product drives the P&L?
--     KPI: Revenue per product, product mix, average yield
SELECT
    a.product_id,
    p.product_name,
    SUM(a.total_revenue)                                           AS total_revenue,
    SUM(a.interest_income)                                         AS interest_income,
    SUM(a.disbursed_amount)                                        AS total_disbursed,
    ROUND(100.0 * SUM(a.total_revenue)
          / SUM(SUM(a.total_revenue)) OVER (), 1)                 AS revenue_mix_pct,
    ROUND(100.0 * SUM(a.interest_income)
          / NULLIF(SUM(a.average_loan_book), 0), 2)               AS portfolio_yield_pct
FROM monthly_actuals_finance a
JOIN dim_product p ON a.product_id = p.product_id
GROUP BY a.product_id, p.product_name
ORDER BY total_revenue DESC;


-- B4. Revenue by region
--     KPI: Regional P&L contribution
SELECT
    a.region_id,
    r.region_name,
    SUM(a.total_revenue)     AS total_revenue,
    SUM(a.ebitda)            AS ebitda,
    SUM(a.pat)               AS pat,
    ROUND(100.0 * SUM(a.total_revenue)
          / SUM(SUM(a.total_revenue)) OVER (), 1) AS revenue_mix_pct
FROM monthly_actuals_finance a
JOIN dim_region r ON a.region_id = r.region_id
GROUP BY a.region_id, r.region_name
ORDER BY total_revenue DESC;


-- B5. Loan-level interest income reconstruction
--     KPI: Effective yield per loan, rate vs product benchmark
SELECT
    l.loan_id,
    l.product_id,
    l.region_id,
    l.loan_amount,
    l.interest_rate_pct,
    l.tenure_months,
    p.base_interest_rate_pct,
    l.interest_rate_pct - p.base_interest_rate_pct  AS rate_premium_bps,
    l.processing_fee_amount,
    l.processing_fee_pct
FROM loan_disbursals_historical l
JOIN dim_product p ON l.product_id = p.product_id
ORDER BY rate_premium_bps DESC
LIMIT 100;

-- ============================================================
-- SECTION C: COST KPIs
-- Business question: What are we spending money on,
-- how does it split fixed vs variable, and is it under control?
-- ============================================================

-- C1. Monthly total opex breakdown by cost category
--     KPI: Cost by bucket, fixed vs variable split
SELECT
    month,
    cost_category,
    fixed_variable_flag,
    SUM(amount)   AS total_amount
FROM monthly_opex
GROUP BY month, cost_category, fixed_variable_flag
ORDER BY month, total_amount DESC;


-- C2. Employee cost trend — headcount and cost per head
--     KPI: Headcount growth, avg CTC, total employee cost
SELECT
    month,
    SUM(closing_headcount)                                      AS total_headcount,
    SUM(employee_cost)                                          AS total_employee_cost,
    ROUND(SUM(employee_cost) / NULLIF(SUM(closing_headcount), 0), 0) AS cost_per_head
FROM headcount_plan
GROUP BY month
ORDER BY month;


-- C3. Cost of funds vs loan book — is borrowing cost rising?
--     KPI: Borrowing rate trend, cost of funds as % of book
SELECT
    month,
    average_loan_book,
    avg_borrowing_rate_pct,
    cost_of_funds_amount,
    ROUND(100.0 * cost_of_funds_amount
          / NULLIF(average_loan_book, 0), 2)   AS cof_as_pct_of_book
FROM cost_of_funds
ORDER BY month;


-- C4. Marketing spend efficiency — CAC trend by product and channel
--     KPI: Spend, customers acquired, CAC, MoM CAC change
SELECT
    month,
    product_id,
    channel_id,
    SUM(spend_amount)                                              AS spend,
    SUM(new_customers_acquired)                                    AS new_customers,
    ROUND(SUM(spend_amount)
          / NULLIF(SUM(new_customers_acquired), 0), 0)            AS cac
FROM marketing_spend
GROUP BY month, product_id, channel_id
ORDER BY month, product_id, cac ASC;


-- C5. Full cost waterfall — all cost lines consolidated by month
--     KPI: Total opex composition from actuals P&L
SELECT
    month,
    SUM(cost_of_funds)      AS cost_of_funds,
    SUM(credit_loss)        AS credit_loss,
    SUM(marketing_spend)    AS marketing_spend,
    SUM(employee_cost)      AS employee_cost,
    SUM(technology_cost)    AS technology_cost,
    SUM(collection_cost)    AS collection_cost,
    SUM(admin_cost)         AS admin_cost,
    SUM(compliance_cost)    AS compliance_cost,
    SUM(depreciation)       AS depreciation,
    SUM(other_opex)         AS other_opex,
    SUM(total_opex)         AS total_opex,
    ROUND(100.0 * SUM(cost_of_funds)   / NULLIF(SUM(total_opex), 0), 1) AS cof_mix_pct,
    ROUND(100.0 * SUM(credit_loss)     / NULLIF(SUM(total_opex), 0), 1) AS credit_loss_mix_pct,
    ROUND(100.0 * SUM(employee_cost)   / NULLIF(SUM(total_opex), 0), 1) AS employee_mix_pct
FROM monthly_actuals_finance
GROUP BY month
ORDER BY month;


-- ============================================================
-- SECTION D: CREDIT RISK KPIs
-- Business question: How healthy is our loan portfolio?
-- Who is defaulting, at what rate, and how do we recover?
-- ============================================================

-- D1. DPD bucket distribution — portfolio health snapshot
--     KPI: Current vs overdue vs written-off EMI count and amount
SELECT
    dpd_bucket,
    COUNT(*)                              AS emi_count,
    SUM(total_due)                        AS total_due,
    SUM(amount_paid)                      AS amount_paid,
    SUM(total_due) - SUM(amount_paid)     AS outstanding_overdue,
    ROUND(100.0 * COUNT(*)
          / SUM(COUNT(*)) OVER (), 1)    AS pct_of_total_emis
FROM repayment_performance
GROUP BY dpd_bucket
ORDER BY
    CASE dpd_bucket
        WHEN 'Current' THEN 1
        WHEN '1-30'    THEN 2
        WHEN '31-60'   THEN 3
        WHEN '61-90'   THEN 4
        WHEN '90+'     THEN 5
        ELSE 6
    END;


-- D2. Monthly delinquency rate trend
--     KPI: % EMIs overdue each month (early warning signal)
SELECT
    due_month,
    COUNT(*)                                                              AS total_emis,
    SUM(CASE WHEN dpd_bucket != 'Current' THEN 1 ELSE 0 END)            AS overdue_emis,
    SUM(CASE WHEN dpd_bucket = '90+'      THEN 1 ELSE 0 END)            AS npa_emis,
    ROUND(100.0 * SUM(CASE WHEN dpd_bucket != 'Current' THEN 1 ELSE 0 END)
          / NULLIF(COUNT(*), 0), 1)                                      AS delinquency_rate_pct,
    ROUND(100.0 * SUM(CASE WHEN dpd_bucket = '90+'      THEN 1 ELSE 0 END)
          / NULLIF(COUNT(*), 0), 1)                                      AS npa_rate_pct
FROM repayment_performance
GROUP BY due_month
ORDER BY due_month;


-- D3. Roll rate matrix — how borrowers move between DPD buckets
--     KPI: % curing vs worsening each month (core credit risk metric)
WITH monthly_dpd AS (
    SELECT
        loan_id,
        due_month,
        dpd_bucket,
        LAG(dpd_bucket) OVER (PARTITION BY loan_id ORDER BY due_month) AS prev_dpd_bucket
    FROM repayment_performance
)
SELECT
    prev_dpd_bucket              AS from_bucket,
    dpd_bucket                   AS to_bucket,
    COUNT(*)                     AS transitions,
    ROUND(100.0 * COUNT(*)
          / SUM(COUNT(*)) OVER (PARTITION BY prev_dpd_bucket), 1) AS transition_rate_pct
FROM monthly_dpd
WHERE prev_dpd_bucket IS NOT NULL
GROUP BY prev_dpd_bucket, dpd_bucket
ORDER BY
    CASE prev_dpd_bucket
        WHEN 'Current' THEN 1 WHEN '1-30' THEN 2
        WHEN '31-60'   THEN 3 WHEN '61-90' THEN 4 WHEN '90+' THEN 5
    END,
    CASE dpd_bucket
        WHEN 'Current' THEN 1 WHEN '1-30' THEN 2
        WHEN '31-60'   THEN 3 WHEN '61-90' THEN 4 WHEN '90+' THEN 5
    END;


-- D4. Write-off and recovery summary by product
--     KPI: Write-off rate, recovery rate, net credit loss
SELECT
    l.product_id,
    p.product_name,
    COUNT(DISTINCT l.loan_id)                                   AS total_loans,
    SUM(r.write_off_amount)                                     AS gross_write_off,
    SUM(r.recovery_amount)                                      AS total_recovery,
    SUM(r.write_off_amount) - SUM(r.recovery_amount)            AS net_credit_loss,
    ROUND(100.0 * SUM(r.write_off_flag)
          / NULLIF(COUNT(r.repayment_id), 0), 2)               AS write_off_rate_pct,
    ROUND(100.0 * SUM(r.recovery_amount)
          / NULLIF(SUM(r.write_off_amount), 0), 1)             AS recovery_rate_pct
FROM repayment_performance r
JOIN loan_disbursals_historical l ON r.loan_id = l.loan_id
JOIN dim_product p ON l.product_id = p.product_id
GROUP BY l.product_id, p.product_name
ORDER BY net_credit_loss DESC;


-- D5. Credit loss ratio by month (actual vs budget)
--     KPI: Credit loss as % of average loan book
SELECT
    a.month,
    SUM(a.credit_loss)                                          AS actual_credit_loss,
    SUM(b.budget_credit_loss)                                   AS budget_credit_loss,
    AVG(c.average_loan_book)                                    AS avg_loan_book,
    ROUND(100.0 * SUM(a.credit_loss)
          / NULLIF(AVG(c.average_loan_book), 0), 2)            AS actual_loss_ratio_pct,
    ROUND(100.0 * SUM(b.budget_credit_loss)
          / NULLIF(AVG(c.average_loan_book), 0), 2)            AS budget_loss_ratio_pct
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month AND a.product_id = b.product_id
                     AND a.region_id = b.region_id
JOIN cost_of_funds c  ON a.month = c.month
GROUP BY a.month
ORDER BY a.month;


-- D6. Risk band performance — which risk segment performs best?
--     KPI: Default rate by Prime / Near-Prime / Subprime
SELECT
    l.risk_band,
    COUNT(DISTINCT l.loan_id)                                   AS total_loans,
    SUM(l.loan_amount)                                          AS total_disbursed,
    SUM(CASE WHEN l.loan_status = 'Written Off' THEN 1 ELSE 0 END) AS written_off_count,
    SUM(CASE WHEN l.loan_status = 'Delinquent'  THEN 1 ELSE 0 END) AS delinquent_count,
    ROUND(100.0 * SUM(CASE WHEN l.loan_status = 'Written Off' THEN 1 ELSE 0 END)
          / NULLIF(COUNT(DISTINCT l.loan_id), 0), 2)           AS write_off_rate_pct,
    ROUND(AVG(l.interest_rate_pct), 2)                         AS avg_interest_rate
FROM loan_disbursals_historical l
GROUP BY l.risk_band
ORDER BY write_off_rate_pct DESC;


-- ============================================================
-- SECTION E: PROFITABILITY KPIs
-- Business question: Are we making money? At what margin?
-- Which products / regions are profitable?
-- ============================================================

-- E1. Monthly P&L summary — full income statement
--     KPI: Revenue, opex, EBITDA, EBIT, PAT, margins
SELECT
    month,
    SUM(total_revenue)     AS revenue,
    SUM(total_opex)        AS total_opex,
    SUM(ebitda)            AS ebitda,
    SUM(ebit)              AS ebit,
    SUM(tax)               AS tax,
    SUM(pat)               AS pat,
    ROUND(100.0 * SUM(ebitda) / NULLIF(SUM(total_revenue), 0), 1) AS ebitda_margin_pct,
    ROUND(100.0 * SUM(pat)    / NULLIF(SUM(total_revenue), 0), 1) AS pat_margin_pct
FROM monthly_actuals_finance
GROUP BY month
ORDER BY month;


-- E2. Product-level P&L — which product is most profitable?
--     KPI: Revenue, credit loss, contribution, EBITDA per product
SELECT
    a.product_id,
    p.product_name,
    SUM(a.total_revenue)                                        AS revenue,
    SUM(a.cost_of_funds)                                        AS cost_of_funds,
    SUM(a.credit_loss)                                          AS credit_loss,
    SUM(a.total_revenue) - SUM(a.cost_of_funds)
                         - SUM(a.credit_loss)                  AS gross_contribution,
    SUM(a.ebitda)                                               AS ebitda,
    ROUND(100.0 * SUM(a.ebitda)
          / NULLIF(SUM(a.total_revenue), 0), 1)                AS ebitda_margin_pct
FROM monthly_actuals_finance a
JOIN dim_product p ON a.product_id = p.product_id
GROUP BY a.product_id, p.product_name
ORDER BY ebitda DESC;


-- E3. Region-level P&L — which city is most profitable?
--     KPI: Revenue, opex, EBITDA, PAT per region
SELECT
    a.region_id,
    r.region_name,
    SUM(a.total_revenue)   AS revenue,
    SUM(a.total_opex)      AS total_opex,
    SUM(a.ebitda)          AS ebitda,
    SUM(a.pat)             AS pat,
    ROUND(100.0 * SUM(a.ebitda)
          / NULLIF(SUM(a.total_revenue), 0), 1) AS ebitda_margin_pct
FROM monthly_actuals_finance a
JOIN dim_region r ON a.region_id = r.region_id
GROUP BY a.region_id, r.region_name
ORDER BY ebitda DESC;


-- E4. Break-even analysis — at what disbursal volume do we break even?
--     KPI: Fixed cost base, variable margin per loan, break-even loan count
WITH monthly_summary AS (
    SELECT
        a.month,
        SUM(a.total_revenue)                     AS revenue,
        SUM(a.total_opex)                        AS total_opex,
        SUM(a.ebitda)                            AS ebitda,
        SUM(a.disbursals)                        AS disbursals,
        o.fixed_cost,
        o.variable_cost
    FROM monthly_actuals_finance a
    JOIN (
        SELECT month,
               SUM(CASE WHEN fixed_variable_flag = 'Fixed'    THEN amount ELSE 0 END) AS fixed_cost,
               SUM(CASE WHEN fixed_variable_flag = 'Variable' THEN amount ELSE 0 END) AS variable_cost
        FROM monthly_opex GROUP BY month
    ) o ON a.month = o.month
    GROUP BY a.month, o.fixed_cost, o.variable_cost
)
SELECT
    month,
    disbursals,
    revenue,
    ebitda,
    fixed_cost,
    variable_cost,
    ROUND(revenue / NULLIF(disbursals, 0), 0)          AS revenue_per_loan,
    ROUND(variable_cost / NULLIF(disbursals, 0), 0)    AS variable_cost_per_loan,
    ROUND(revenue / NULLIF(disbursals, 0), 0)
    - ROUND(variable_cost / NULLIF(disbursals, 0), 0)  AS contribution_per_loan,
    ROUND(fixed_cost /
          NULLIF(ROUND(revenue / NULLIF(disbursals, 0), 0)
                 - ROUND(variable_cost / NULLIF(disbursals, 0), 0), 0), 0) AS breakeven_loans
FROM monthly_summary
ORDER BY month;


-- ============================================================
-- SECTION F: ACTUAL VS BUDGET VARIANCE
-- Business question: Where did we miss plan, by how much,
-- and was it a volume miss or a price/yield miss?
-- ============================================================

-- F1. Full P&L actual vs budget variance by month
--     KPI: Absolute variance and % variance on every P&L line
SELECT
    a.month,
    SUM(a.total_revenue)              AS actual_revenue,
    SUM(b.budget_total_revenue)       AS budget_revenue,
    SUM(a.total_revenue)
    - SUM(b.budget_total_revenue)     AS revenue_variance,
    ROUND(100.0 * (SUM(a.total_revenue) - SUM(b.budget_total_revenue))
          / NULLIF(SUM(b.budget_total_revenue), 0), 1) AS revenue_var_pct,

    SUM(a.ebitda)                     AS actual_ebitda,
    SUM(b.budget_ebitda)              AS budget_ebitda,
    SUM(a.ebitda) - SUM(b.budget_ebitda) AS ebitda_variance,
    ROUND(100.0 * (SUM(a.ebitda) - SUM(b.budget_ebitda))
          / NULLIF(SUM(b.budget_ebitda), 0), 1)        AS ebitda_var_pct,

    SUM(a.pat)                        AS actual_pat,
    SUM(b.budget_pat)                 AS budget_pat,
    SUM(a.pat) - SUM(b.budget_pat)    AS pat_variance,
    ROUND(100.0 * (SUM(a.pat) - SUM(b.budget_pat))
          / NULLIF(SUM(b.budget_pat), 0), 1)           AS pat_var_pct
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
GROUP BY a.month
ORDER BY a.month;


-- F2. Volume variance — did we disburse more or fewer loans than planned?
--     KPI: Disbursal count, disbursed amount, avg loan size vs budget
SELECT
    a.month,
    SUM(a.disbursals)                     AS actual_disbursals,
    SUM(b.budget_disbursals)              AS budget_disbursals,
    SUM(a.disbursals) - SUM(b.budget_disbursals) AS disbursal_variance,

    SUM(a.disbursed_amount)               AS actual_amount,
    SUM(b.budget_disbursed_amount)        AS budget_amount,
    SUM(a.disbursed_amount)
    - SUM(b.budget_disbursed_amount)      AS amount_variance,

    ROUND(AVG(a.avg_loan_size), 0)        AS actual_avg_loan_size,
    ROUND(AVG(b.budget_avg_loan_size), 0) AS budget_avg_loan_size
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
GROUP BY a.month
ORDER BY a.month;


-- F3. Credit loss variance — did defaults exceed expectations?
--     KPI: Actual vs budgeted credit loss, variance amount and %
SELECT
    a.month,
    a.product_id,
    SUM(a.credit_loss)               AS actual_credit_loss,
    SUM(b.budget_credit_loss)        AS budget_credit_loss,
    SUM(a.credit_loss)
    - SUM(b.budget_credit_loss)      AS credit_loss_variance,
    ROUND(100.0 * (SUM(a.credit_loss) - SUM(b.budget_credit_loss))
          / NULLIF(SUM(b.budget_credit_loss), 0), 1) AS credit_loss_var_pct
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
GROUP BY a.month, a.product_id
ORDER BY a.month, credit_loss_variance DESC;


-- F4. Cost variance — which cost line is over budget?
--     KPI: Each cost line actual vs budget, sorted by worst overspend
SELECT
    a.month,
    SUM(a.employee_cost)      - SUM(b.budget_employee_cost)   AS employee_variance,
    SUM(a.technology_cost)    - SUM(b.budget_technology_cost) AS tech_variance,
    SUM(a.marketing_spend)    - SUM(b.budget_marketing_spend) AS marketing_variance,
    SUM(a.collection_cost)    - SUM(b.budget_collection_cost) AS collection_variance,
    SUM(a.admin_cost)         - SUM(b.budget_admin_cost)      AS admin_variance,
    SUM(a.total_opex)         - SUM(b.budget_total_opex)      AS total_opex_variance
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
GROUP BY a.month
ORDER BY a.month;


-- F5. Price-volume decomposition of revenue variance
--     KPI: How much of the revenue miss was volume vs yield?
--     Volume effect = (Actual disbursals - Budget disbursals) × Budget avg loan size × Budget yield
--     Price effect  = (Actual yield - Budget yield) × Actual loan book
SELECT
    a.month,
    SUM(a.disbursals)                                       AS actual_disbursals,
    SUM(b.budget_disbursals)                                AS budget_disbursals,
    ROUND(AVG(a.avg_loan_size), 0)                          AS actual_avg_size,
    ROUND(AVG(b.budget_avg_loan_size), 0)                   AS budget_avg_size,
    SUM(a.total_revenue)                                    AS actual_revenue,
    SUM(b.budget_total_revenue)                             AS budget_revenue,
    SUM(a.total_revenue) - SUM(b.budget_total_revenue)      AS total_variance,
    ROUND(
        (SUM(a.disbursals) - SUM(b.budget_disbursals))
        * AVG(b.budget_avg_loan_size)
        * AVG(b.budget_interest_income / NULLIF(b.budget_disbursed_amount, 0))
    , 0)                                                    AS volume_effect,
    ROUND(
        (SUM(a.total_revenue) - SUM(b.budget_total_revenue))
        - (SUM(a.disbursals) - SUM(b.budget_disbursals))
          * AVG(b.budget_avg_loan_size)
          * AVG(b.budget_interest_income / NULLIF(b.budget_disbursed_amount, 0))
    , 0)                                                    AS price_mix_effect
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
GROUP BY a.month
ORDER BY a.month;


-- ============================================================
-- SECTION G: UNIT ECONOMICS & CUSTOMER KPIs
-- Business question: Is each customer profitable?
-- What is the LTV, payback period, and which segment is best?
-- ============================================================

-- G1. Customer acquisition cost (CAC) by channel and product
--     KPI: Spend per new customer acquired, trend over time
SELECT
    ms.month,
    ms.product_id,
    dc.channel_name,
    ms.channel_id,
    SUM(ms.spend_amount)                                            AS total_spend,
    SUM(ms.new_customers_acquired)                                  AS new_customers,
    ROUND(SUM(ms.spend_amount)
          / NULLIF(SUM(ms.new_customers_acquired), 0), 0)          AS cac
FROM marketing_spend ms
JOIN dim_channel dc ON ms.channel_id = dc.channel_id
GROUP BY ms.month, ms.product_id, ms.channel_id, dc.channel_name
ORDER BY ms.month, cac ASC;


-- G2. Average revenue per customer (ARPC) and contribution margin
--     KPI: Revenue earned per customer per month
SELECT
    a.month,
    SUM(a.total_revenue)                                               AS total_revenue,
    SUM(a.new_customers) + SUM(a.repeat_customers)                     AS total_customers,
    ROUND(SUM(a.total_revenue)
          / NULLIF(SUM(a.new_customers) + SUM(a.repeat_customers), 0), 0) AS arpc,
    SUM(a.total_revenue)
    - SUM(a.cost_of_funds)
    - SUM(a.credit_loss)
    - SUM(a.marketing_spend)                                           AS gross_contribution,
    ROUND((SUM(a.total_revenue)
           - SUM(a.cost_of_funds)
           - SUM(a.credit_loss)
           - SUM(a.marketing_spend))
          / NULLIF(SUM(a.new_customers) + SUM(a.repeat_customers), 0), 0) AS contribution_per_customer
FROM monthly_actuals_finance a
GROUP BY a.month
ORDER BY a.month;


-- G3. Customer segmentation by risk band and income
--     KPI: Portfolio quality by segment, bureau score distribution
SELECT
    risk_band,
    employment_type,
    COUNT(customer_id)                   AS customer_count,
    ROUND(AVG(bureau_score), 0)          AS avg_bureau_score,
    ROUND(AVG(monthly_income), 0)        AS avg_monthly_income,
    SUM(is_repeat_customer)              AS repeat_customers,
    ROUND(100.0 * SUM(is_repeat_customer)
          / NULLIF(COUNT(customer_id), 0), 1) AS repeat_rate_pct
FROM customer_master
GROUP BY risk_band, employment_type
ORDER BY risk_band, customer_count DESC;


-- G4. Repeat customer loan behaviour — do repeat customers borrow more?
--     KPI: Loan size, interest rate, tenure comparison new vs repeat
SELECT
    is_repeat_loan,
    COUNT(loan_id)                      AS loan_count,
    ROUND(AVG(loan_amount), 0)          AS avg_loan_amount,
    ROUND(AVG(interest_rate_pct), 2)    AS avg_interest_rate,
    ROUND(AVG(tenure_months), 1)        AS avg_tenure_months,
    ROUND(AVG(processing_fee_pct), 2)   AS avg_processing_fee_pct,
    SUM(CASE WHEN loan_status = 'Written Off' THEN 1 ELSE 0 END) AS written_off,
    ROUND(100.0 * SUM(CASE WHEN loan_status = 'Written Off' THEN 1 ELSE 0 END)
          / NULLIF(COUNT(loan_id), 0), 2) AS write_off_rate_pct
FROM loan_disbursals_historical
GROUP BY is_repeat_loan;


-- G5. Opex per customer — operating efficiency metric
--     KPI: Total opex divided by active customers per month
SELECT
    a.month,
    SUM(a.new_customers) + SUM(a.repeat_customers) AS active_customers,
    SUM(a.total_opex)                               AS total_opex,
    ROUND(SUM(a.total_opex)
          / NULLIF(SUM(a.new_customers) + SUM(a.repeat_customers), 0), 0) AS opex_per_customer
FROM monthly_actuals_finance a
GROUP BY a.month
ORDER BY a.month;


-- ============================================================
-- SECTION H: MANAGEMENT SUMMARY VIEWS
-- Pre-built rollups for executive reporting
-- ============================================================

-- H1. Executive dashboard — single-row monthly scorecard
--     All critical KPIs in one row per month
SELECT
    a.month,
    SUM(a.disbursals)                                                AS disbursals,
    SUM(a.disbursed_amount)                                          AS disbursed_amount,
    AVG(c.closing_loan_book)                                         AS loan_book,
    SUM(a.total_revenue)                                             AS revenue,
    SUM(a.ebitda)                                                    AS ebitda,
    SUM(a.pat)                                                       AS pat,
    ROUND(100.0 * SUM(a.ebitda) / NULLIF(SUM(a.total_revenue), 0), 1) AS ebitda_margin_pct,
    ROUND(100.0 * SUM(a.pat)    / NULLIF(SUM(a.total_revenue), 0), 1) AS pat_margin_pct,
    ROUND(100.0 * (SUM(a.interest_income) - SUM(a.cost_of_funds))
          / NULLIF(AVG(c.average_loan_book), 0), 2)                  AS nim_pct,
    ROUND(100.0 * SUM(a.credit_loss)
          / NULLIF(AVG(c.average_loan_book), 0), 2)                  AS credit_loss_ratio_pct,
    SUM(b.budget_ebitda)                                             AS budget_ebitda,
    SUM(a.ebitda) - SUM(b.budget_ebitda)                            AS ebitda_vs_budget
FROM monthly_actuals_finance a
JOIN monthly_budget b ON a.month = b.month
                     AND a.product_id = b.product_id
                     AND a.region_id  = b.region_id
JOIN cost_of_funds c  ON a.month = c.month
GROUP BY a.month
ORDER BY a.month;


-- H2. YTD performance summary — cumulative P&L
--     KPI: Year-to-date revenue, EBITDA, PAT
SELECT
    SUBSTR(month, 1, 4)                           AS year,
    SUM(total_revenue)                            AS ytd_revenue,
    SUM(ebitda)                                   AS ytd_ebitda,
    SUM(pat)                                      AS ytd_pat,
    ROUND(100.0 * SUM(ebitda)
          / NULLIF(SUM(total_revenue), 0), 1)    AS ytd_ebitda_margin_pct,
    SUM(disbursals)                               AS ytd_disbursals,
    SUM(disbursed_amount)                         AS ytd_disbursed_amount
FROM monthly_actuals_finance
GROUP BY SUBSTR(month, 1, 4)
ORDER BY year;


-- H3. Quarter-on-quarter growth
--     KPI: Revenue, EBITDA, PAT growth by quarter
SELECT
    SUBSTR(month, 1, 4) || '-Q'
    || CAST(CAST(SUBSTR(month, 6, 2) AS INTEGER) / 4 + 1 AS TEXT) AS quarter,
    SUM(total_revenue)    AS revenue,
    SUM(ebitda)           AS ebitda,
    SUM(pat)              AS pat,
    SUM(disbursals)       AS disbursals
FROM monthly_actuals_finance
GROUP BY 1
ORDER BY 1;


-- H4. Top 10 customers by total loan exposure
--     KPI: Concentration risk — how much is riding on top borrowers?
SELECT
    cm.customer_id,
    cm.risk_band,
    cm.occupation_type,
    COUNT(l.loan_id)           AS loan_count,
    SUM(l.loan_amount)         AS total_exposure,
    MAX(l.loan_status)         AS latest_status
FROM loan_disbursals_historical l
JOIN customer_master cm ON l.customer_id = cm.customer_id
GROUP BY cm.customer_id, cm.risk_band, cm.occupation_type
ORDER BY total_exposure DESC
LIMIT 10;


-- H5. Channel mix shift over time — are we becoming more digital?
--     KPI: Digital vs partner vs organic channel share by month
SELECT
    ms.month,
    dc.channel_group,
    SUM(ms.spend_amount)                                             AS spend,
    SUM(ms.new_customers_acquired)                                   AS customers,
    ROUND(100.0 * SUM(ms.new_customers_acquired)
          / SUM(SUM(ms.new_customers_acquired)) OVER (PARTITION BY ms.month), 1) AS channel_share_pct
FROM marketing_spend ms
JOIN dim_channel dc ON ms.channel_id = dc.channel_id
GROUP BY ms.month, dc.channel_group
ORDER BY ms.month, channel_share_pct DESC;


-- ============================================================
-- END OF QUERY LIBRARY
-- Total queries: 30 across 8 sections
-- Sections: A=Volume, B=Revenue, C=Cost, D=Credit Risk,
--           E=Profitability, F=Actual vs Budget,
--           G=Unit Economics, H=Management Summary
-- ============================================================

















































































































































