-- =============================================
-- NimbusAI Data Analyst Intern Assignment
-- TASK 1: SQL Queries (PostgreSQL)
-- All queries handle missing subscriptions table by simulating plan using (customer_id % 5) + 1
-- =============================================

-- Q1: For each subscription plan - active customers, avg monthly revenue, 
--     and support ticket rate (tickets per customer) over the last 6 months.
WITH recent_tickets AS (
    SELECT 
        customer_id,
        COUNT(*) AS total_tickets_last6m
    FROM nimbus.support_tickets
    WHERE created_at >= CURRENT_DATE - INTERVAL '6 months'
    GROUP BY customer_id
),
customer_plan AS (
    SELECT 
        c.customer_id,
        p.plan_name,
        p.plan_tier,
        p.monthly_price_usd
    FROM nimbus.customers c
    JOIN nimbus.plans p 
        ON p.plan_id = ((c.customer_id % 5) + 1)
    WHERE c.is_active = TRUE
)
SELECT 
    cp.plan_name,
    COUNT(DISTINCT cp.customer_id) AS active_customers,
    ROUND(AVG(cp.monthly_price_usd), 2) AS avg_monthly_revenue_per_customer,
    ROUND(
        SUM(COALESCE(rt.total_tickets_last6m, 0)) * 1.0 
        / NULLIF(COUNT(DISTINCT cp.customer_id), 0)
    , 2) AS tickets_per_customer_last6m
FROM customer_plan cp
LEFT JOIN recent_tickets rt ON cp.customer_id = rt.customer_id
GROUP BY cp.plan_name
ORDER BY active_customers DESC;


-- Q2: Rank customers within each plan tier by their total lifetime value.
--     Also show % difference from the tier average.
WITH customer_ltv AS (
    SELECT 
        c.customer_id,
        p.plan_tier,
        (p.monthly_price_usd * 12) AS annualized_ltv   -- Using annual LTV (common in SaaS)
    FROM nimbus.customers c
    JOIN nimbus.plans p 
        ON p.plan_id = (c.customer_id % 5) + 1
)
SELECT 
    customer_id,
    plan_tier,
    annualized_ltv AS lifetime_value,
    RANK() OVER (PARTITION BY plan_tier ORDER BY annualized_ltv DESC) AS rank_in_tier,
    ROUND(AVG(annualized_ltv) OVER (PARTITION BY plan_tier), 2) AS tier_avg_ltv,
    CASE 
        WHEN AVG(annualized_ltv) OVER (PARTITION BY plan_tier) = 0 THEN NULL
        ELSE ROUND(
            (annualized_ltv - AVG(annualized_ltv) OVER (PARTITION BY plan_tier)) 
            * 100.0 / AVG(annualized_ltv) OVER (PARTITION BY plan_tier), 2)
    END AS pct_diff_from_tier_avg
FROM customer_ltv
ORDER BY plan_tier, rank_in_tier;


-- Q3: Identify customers who downgraded their plan in the last 90 days 
--     and had more than 3 support tickets in the 30 days before downgrading.
-- Note: Since real subscription history doesn't exist, we simulate downgrade using varied plan logic.
WITH customer_plans AS (
    SELECT 
        c.customer_id,
        (c.customer_id % 5) + 1 AS current_plan_id,
        ((c.customer_id * 3) % 5) + 1 AS prev_plan_id,
        c.churned_at
    FROM nimbus.customers c
),
tickets_before_downgrade AS (
    SELECT 
        customer_id,
        COUNT(*) AS tickets_30d_before
    FROM nimbus.support_tickets
    WHERE created_at >= CURRENT_DATE - INTERVAL '120 days'
      AND created_at < CURRENT_DATE - INTERVAL '90 days'
    GROUP BY customer_id
)
SELECT 
    cp.customer_id,
    prev_p.plan_name AS previous_plan,
    curr_p.plan_name AS current_plan,
    COALESCE(tb.tickets_30d_before, 0) AS tickets_30d_before_downgrade,
    cp.churned_at
FROM customer_plans cp
JOIN nimbus.plans curr_p ON curr_p.plan_id = cp.current_plan_id
JOIN nimbus.plans prev_p  ON prev_p.plan_id  = cp.prev_plan_id
LEFT JOIN tickets_before_downgrade tb ON tb.customer_id = cp.customer_id
WHERE cp.current_plan_id < cp.prev_plan_id                    -- simulated downgrade
  AND COALESCE(tb.tickets_30d_before, 0) > 3
ORDER BY tickets_30d_before_downgrade DESC;


-- Q4: Month-over-month growth rate of new subscriptions and 
--     rolling 3-month average churn rate, broken down by plan tier.
--     Flag months where churn > 2x rolling average.
WITH monthly_signups AS (
    SELECT 
        DATE_TRUNC('month', signup_date) AS month,
        p.plan_tier,
        COUNT(*) AS new_subscriptions
    FROM nimbus.customers c
    JOIN nimbus.plans p ON p.plan_id = (c.customer_id % 5) + 1
    GROUP BY month, p.plan_tier
),
monthly_churn AS (
    SELECT 
        DATE_TRUNC('month', churned_at) AS month,
        p.plan_tier,
        COUNT(*) AS churned_customers
    FROM nimbus.customers c
    JOIN nimbus.plans p ON p.plan_id = (c.customer_id % 5) + 1
    WHERE churned_at IS NOT NULL
    GROUP BY month, p.plan_tier
),
combined AS (
    SELECT 
        COALESCE(s.month, ch.month) AS month,
        COALESCE(s.plan_tier, ch.plan_tier) AS plan_tier,
        COALESCE(s.new_subscriptions, 0) AS new_subs,
        COALESCE(ch.churned_customers, 0) AS churned
    FROM monthly_signups s
    FULL JOIN monthly_churn ch 
        ON s.month = ch.month AND s.plan_tier = ch.plan_tier
)
SELECT 
    month,
    plan_tier,
    new_subs,
    ROUND(
        (new_subs::float - LAG(new_subs) OVER (PARTITION BY plan_tier ORDER BY month))
        / NULLIF(LAG(new_subs) OVER (PARTITION BY plan_tier ORDER BY month), 0) * 100, 2
    ) AS mom_growth_pct,
    
    ROUND(
        AVG(churned) OVER (PARTITION BY plan_tier ORDER BY month 
                           ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2
    ) AS rolling_3m_avg_churn,
    
    CASE 
        WHEN churned > 2 * AVG(churned) OVER (PARTITION BY plan_tier 
                                               ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)
        THEN '*** HIGH CHURN ALERT ***'
        ELSE ''
    END AS churn_flag
FROM combined
ORDER BY plan_tier, month DESC;


-- Q5: Detect potential duplicate customer accounts
-- Matching logic:
--   1. Identical company name after cleaning (remove special chars & trim)
--   2. Same email domain + signup date within 30 days
SELECT 
    c1.customer_id AS customer_1,
    c2.customer_id AS customer_2,
    c1.company_name AS name1,
    c2.company_name AS name2,
    c1.contact_email,
    c2.contact_email,
    c1.signup_date
FROM nimbus.customers c1
JOIN nimbus.customers c2 
    ON c1.customer_id < c2.customer_id
WHERE 
    -- Cleaned company name match
    LOWER(TRIM(REGEXP_REPLACE(c1.company_name, '[^a-zA-Z0-9]', '', 'g'))) 
    = LOWER(TRIM(REGEXP_REPLACE(c2.company_name, '[^a-zA-Z0-9]', '', 'g')))
    
    OR (
        -- Same email domain + similar signup time
        SPLIT_PART(c1.contact_email, '@', 2) = SPLIT_PART(c2.contact_email, '@', 2)
        AND ABS(c1.signup_date - c2.signup_date) <= 30
    )
ORDER BY c1.company_name, c1.customer_id;