-- Online school: DataLens dataset sources (PostgreSQL).
-- Execute each statement separately. Sections 1–3 are DataLens sources.
-- In DataLens, omit the terminating semicolon when adding a SQL source.
-- Public dashboard: https://datalens.yandex/tadpfzpbwq3kc?_share_link=public

-- 1. marketing_analytics: Last Paid Click, costs and site traffic.
-- Ratios (CPU, CPL, CPPU, ROI and conversions) are calculated in DataLens
-- after aggregation. Missing costs are not treated as zero.
-- site_visitors_count is distinct only within each date and UTM group.
-- Use the second source for distinct visitors across the selected period.
WITH paid_sessions AS (
    SELECT
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),

attributed_leads AS (
    SELECT DISTINCT ON (l.lead_id)
        s.visitor_id,
        s.visit_date,
        s.utm_source,
        s.utm_medium,
        s.utm_campaign,
        l.lead_id,
        l.created_at,
        l.amount,
        l.status_id,
        CASE l.closing_reason
            WHEN 'successful_sale' THEN 'Успешная продажа'
            WHEN 'not_realized' THEN 'Не реализовано'
            WHEN 'in_progress' THEN 'В работе'
        END AS closing_reason
    FROM paid_sessions AS s
    INNER JOIN leads AS l
        ON
            s.visitor_id = l.visitor_id
            AND s.visit_date <= l.created_at
    ORDER BY
        l.lead_id ASC,
        s.visit_date DESC,
        s.utm_source ASC,
        s.utm_medium ASC,
        s.utm_campaign ASC
),

last_paid_visits AS (
    SELECT DISTINCT ON (visitor_id)
        visitor_id,
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
    FROM paid_sessions
    ORDER BY
        visitor_id ASC,
        visit_date DESC NULLS LAST,
        utm_source ASC,
        utm_medium ASC,
        utm_campaign ASC
),

attribution AS (
    SELECT
        visitor_id,
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        lead_id,
        created_at,
        amount,
        closing_reason,
        status_id
    FROM attributed_leads

    UNION ALL

    SELECT
        v.visitor_id,
        v.visit_date,
        v.utm_source,
        v.utm_medium,
        v.utm_campaign,
        NULL AS lead_id,
        NULL AS created_at,
        NULL AS amount,
        NULL AS closing_reason,
        NULL AS status_id
    FROM last_paid_visits AS v
    WHERE NOT EXISTS (
        SELECT 1
        FROM attributed_leads AS l
        WHERE l.visitor_id = v.visitor_id
    )
),

attribution_by_day AS (
    SELECT
        visitor_id,
        utm_source,
        utm_medium,
        utm_campaign,
        lead_id,
        amount,
        status_id,
        CAST(visit_date AS DATE) AS visit_date
    FROM attribution
),

visitor_metrics AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(DISTINCT visitor_id) AS visitors_count,
        COUNT(lead_id) AS leads_count,
        COUNT(lead_id) FILTER (WHERE status_id = 142) AS purchases_count,
        SUM(amount) FILTER (WHERE status_id = 142) AS revenue
    FROM attribution_by_day
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

all_ads AS (
    SELECT
        utm_source,
        utm_medium,
        utm_campaign,
        daily_spent,
        CAST(campaign_date AS DATE) AS visit_date
    FROM vk_ads

    UNION ALL

    SELECT
        utm_source,
        utm_medium,
        utm_campaign,
        daily_spent,
        CAST(campaign_date AS DATE) AS visit_date
    FROM ya_ads
),

ad_costs AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(daily_spent) AS total_cost
    FROM all_ads
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

site_sessions AS (
    SELECT
        visitor_id,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign,
        CAST(visit_date AS DATE) AS visit_date
    FROM sessions
),

site_traffic AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(*) AS site_visits_count,
        COUNT(DISTINCT visitor_id) AS site_visitors_count
    FROM site_sessions
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

visitor_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        CAST(NULL AS NUMERIC) AS total_cost,
        0 AS site_visits_count,
        0 AS site_visitors_count
    FROM visitor_metrics
),

cost_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        total_cost,
        0 AS visitors_count,
        0 AS leads_count,
        0 AS purchases_count,
        CAST(NULL AS NUMERIC) AS revenue,
        0 AS site_visits_count,
        0 AS site_visitors_count
    FROM ad_costs
),

traffic_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        site_visits_count,
        site_visitors_count,
        0 AS visitors_count,
        0 AS leads_count,
        0 AS purchases_count,
        CAST(NULL AS NUMERIC) AS revenue,
        CAST(NULL AS NUMERIC) AS total_cost
    FROM site_traffic
),

daily_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM visitor_parts

    UNION ALL

    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM cost_parts

    UNION ALL

    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM traffic_parts
),

daily_metrics AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(visitors_count) AS visitors_count,
        SUM(total_cost) AS total_cost,
        SUM(leads_count) AS leads_count,
        SUM(purchases_count) AS purchases_count,
        SUM(revenue) AS revenue,
        SUM(site_visits_count) AS site_visits_count,
        SUM(site_visitors_count) AS site_visitors_count
    FROM daily_parts
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
)

SELECT
    visit_date,
    visitors_count,
    utm_source,
    utm_medium,
    utm_campaign,
    total_cost,
    leads_count,
    purchases_count,
    revenue,
    site_visits_count,
    site_visitors_count
FROM daily_metrics
ORDER BY
    visit_date ASC,
    utm_source ASC,
    utm_medium ASC,
    utm_campaign ASC;

-- 2. site_traffic: session-level data for visitor and visit counts.
SELECT
    visitor_id,
    CAST(visit_date AS DATE) AS visit_date,
    source AS utm_source,
    medium AS utm_medium,
    campaign AS utm_campaign,
    1 AS visit_count
FROM sessions;

-- 3. lead_statuses: attributed leads by date, UTM tags and closing reason.
WITH attributed_leads AS (
    SELECT DISTINCT ON (l.lead_id)
        l.lead_id,
        s.visit_date,
        s.source AS utm_source,
        s.medium AS utm_medium,
        s.campaign AS utm_campaign,
        l.closing_reason
    FROM sessions AS s
    INNER JOIN leads AS l
        ON
            s.visitor_id = l.visitor_id
            AND s.visit_date <= l.created_at
    WHERE s.medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
    ORDER BY
        l.lead_id ASC,
        s.visit_date DESC,
        s.source ASC,
        s.medium ASC,
        s.campaign ASC
)

SELECT
    a.utm_source,
    a.utm_medium,
    a.utm_campaign,
    CAST(a.visit_date AS DATE) AS visit_date,
    CASE a.closing_reason
        WHEN 'successful_sale' THEN 'Успешная продажа'
        WHEN 'not_realized' THEN 'Не реализовано'
        WHEN 'in_progress' THEN 'В работе'
        ELSE 'Не указано'
    END AS closing_reason,
    COUNT(*) AS leads_count
FROM attributed_leads AS a
GROUP BY
    CAST(a.visit_date AS DATE),
    a.utm_source,
    a.utm_medium,
    a.utm_campaign,
    a.closing_reason;


-- 4. June: overall, channel and campaign metrics for the presentation.
WITH paid_sessions AS (
    SELECT
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),

attributed_leads AS (
    SELECT DISTINCT ON (l.lead_id)
        s.visitor_id,
        s.visit_date,
        s.utm_source,
        s.utm_medium,
        s.utm_campaign,
        l.lead_id,
        l.created_at,
        l.amount,
        l.status_id,
        CASE l.closing_reason
            WHEN 'successful_sale' THEN 'Успешная продажа'
            WHEN 'not_realized' THEN 'Не реализовано'
            WHEN 'in_progress' THEN 'В работе'
        END AS closing_reason
    FROM paid_sessions AS s
    INNER JOIN leads AS l
        ON
            s.visitor_id = l.visitor_id
            AND s.visit_date <= l.created_at
    ORDER BY
        l.lead_id ASC,
        s.visit_date DESC,
        s.utm_source ASC,
        s.utm_medium ASC,
        s.utm_campaign ASC
),

last_paid_visits AS (
    SELECT DISTINCT ON (visitor_id)
        visitor_id,
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
    FROM paid_sessions
    ORDER BY
        visitor_id ASC,
        visit_date DESC NULLS LAST,
        utm_source ASC,
        utm_medium ASC,
        utm_campaign ASC
),

attribution AS (
    SELECT
        visitor_id,
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        lead_id,
        created_at,
        amount,
        closing_reason,
        status_id
    FROM attributed_leads

    UNION ALL

    SELECT
        v.visitor_id,
        v.visit_date,
        v.utm_source,
        v.utm_medium,
        v.utm_campaign,
        NULL AS lead_id,
        NULL AS created_at,
        NULL AS amount,
        NULL AS closing_reason,
        NULL AS status_id
    FROM last_paid_visits AS v
    WHERE NOT EXISTS (
        SELECT 1
        FROM attributed_leads AS l
        WHERE l.visitor_id = v.visitor_id
    )
),

attribution_by_day AS (
    SELECT
        visitor_id,
        utm_source,
        utm_medium,
        utm_campaign,
        lead_id,
        amount,
        status_id,
        CAST(visit_date AS DATE) AS visit_date
    FROM attribution
),

visitor_metrics AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(DISTINCT visitor_id) AS visitors_count,
        COUNT(lead_id) AS leads_count,
        COUNT(lead_id) FILTER (WHERE status_id = 142) AS purchases_count,
        SUM(amount) FILTER (WHERE status_id = 142) AS revenue
    FROM attribution_by_day
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

all_ads AS (
    SELECT
        utm_source,
        utm_medium,
        utm_campaign,
        daily_spent,
        CAST(campaign_date AS DATE) AS visit_date
    FROM vk_ads

    UNION ALL

    SELECT
        utm_source,
        utm_medium,
        utm_campaign,
        daily_spent,
        CAST(campaign_date AS DATE) AS visit_date
    FROM ya_ads
),

ad_costs AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(daily_spent) AS total_cost
    FROM all_ads
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

site_sessions AS (
    SELECT
        visitor_id,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign,
        CAST(visit_date AS DATE) AS visit_date
    FROM sessions
),

site_traffic AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(*) AS site_visits_count,
        COUNT(DISTINCT visitor_id) AS site_visitors_count
    FROM site_sessions
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

visitor_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        CAST(NULL AS NUMERIC) AS total_cost,
        0 AS site_visits_count,
        0 AS site_visitors_count
    FROM visitor_metrics
),

cost_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        total_cost,
        0 AS visitors_count,
        0 AS leads_count,
        0 AS purchases_count,
        CAST(NULL AS NUMERIC) AS revenue,
        0 AS site_visits_count,
        0 AS site_visitors_count
    FROM ad_costs
),

traffic_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        site_visits_count,
        site_visitors_count,
        0 AS visitors_count,
        0 AS leads_count,
        0 AS purchases_count,
        CAST(NULL AS NUMERIC) AS revenue,
        CAST(NULL AS NUMERIC) AS total_cost
    FROM site_traffic
),

daily_parts AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM visitor_parts

    UNION ALL

    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM cost_parts

    UNION ALL

    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        visitors_count,
        leads_count,
        purchases_count,
        revenue,
        total_cost,
        site_visits_count,
        site_visitors_count
    FROM traffic_parts
),

daily_metrics AS (
    SELECT
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(visitors_count) AS visitors_count,
        SUM(total_cost) AS total_cost,
        SUM(leads_count) AS leads_count,
        SUM(purchases_count) AS purchases_count,
        SUM(revenue) AS revenue,
        SUM(site_visits_count) AS site_visits_count,
        SUM(site_visitors_count) AS site_visitors_count
    FROM daily_parts
    GROUP BY
        visit_date,
        utm_source,
        utm_medium,
        utm_campaign
),

period_metrics AS (
    SELECT
        visitors_count,
        total_cost,
        leads_count,
        purchases_count,
        revenue,
        LOWER(utm_source) AS utm_source,
        LOWER(utm_medium) AS utm_medium,
        LOWER(utm_campaign) AS utm_campaign
    FROM daily_metrics
    WHERE
        visit_date >= DATE '2023-06-01'
        AND visit_date < DATE '2023-07-01'
),

summary AS (
    SELECT
        utm_source,
        utm_medium,
        utm_campaign,
        GROUPING(utm_source, utm_medium, utm_campaign) AS grouping_level,
        SUM(visitors_count) AS visitors_count,
        SUM(total_cost) AS total_cost,
        SUM(leads_count) AS leads_count,
        SUM(purchases_count) AS purchases_count,
        SUM(revenue) AS revenue
    FROM period_metrics
    GROUP BY GROUPING SETS (
        (),
        (utm_source),
        (utm_source, utm_medium, utm_campaign)
    )
)

SELECT
    utm_source,
    utm_medium,
    utm_campaign,
    grouping_level,
    visitors_count,
    total_cost,
    leads_count,
    purchases_count,
    revenue,
    ROUND(total_cost / NULLIF(visitors_count, 0), 2) AS cpu,
    ROUND(total_cost / NULLIF(leads_count, 0), 2) AS cpl,
    ROUND(total_cost / NULLIF(purchases_count, 0), 2) AS cppu,
    ROUND(100.0 * leads_count / NULLIF(visitors_count, 0), 2) AS cr_lead,
    ROUND(100.0 * purchases_count / NULLIF(leads_count, 0), 2) AS cr_sale,
    ROUND(
        100.0 * (COALESCE(revenue, 0) - total_cost)
        / NULLIF(total_cost, 0), 2
    ) AS roi
FROM summary
ORDER BY
    grouping_level DESC,
    revenue DESC NULLS LAST,
    utm_source ASC,
    utm_medium ASC,
    utm_campaign ASC;


-- 5. Time to lead creation, in days (not time to deal closing).
WITH paid_sessions AS (
    SELECT
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),

attributed_leads AS (
    SELECT DISTINCT ON (l.lead_id)
        s.visitor_id,
        s.visit_date,
        s.utm_source,
        s.utm_medium,
        s.utm_campaign,
        l.lead_id,
        l.created_at,
        l.amount,
        l.status_id,
        CASE l.closing_reason
            WHEN 'successful_sale' THEN 'Успешная продажа'
            WHEN 'not_realized' THEN 'Не реализовано'
            WHEN 'in_progress' THEN 'В работе'
        END AS closing_reason
    FROM paid_sessions AS s
    INNER JOIN leads AS l
        ON
            s.visitor_id = l.visitor_id
            AND s.visit_date <= l.created_at
    ORDER BY
        l.lead_id ASC,
        s.visit_date DESC,
        s.utm_source ASC,
        s.utm_medium ASC,
        s.utm_campaign ASC
),

lead_delays AS (
    SELECT
        lead_id,
        status_id,
        EXTRACT(EPOCH FROM (created_at - visit_date)) / 86400.0 AS delay_days
    FROM attributed_leads
    WHERE
        visit_date >= DATE '2023-06-01'
        AND visit_date < DATE '2023-07-01'
),

delay_summary AS (
    SELECT
        COUNT(*) AS leads_count,
        COUNT(*) FILTER (WHERE status_id = 142) AS purchases_count,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delay_days)
            AS median_delay,
        PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delay_days)
            AS p90_delay,
        PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delay_days)
        FILTER (WHERE status_id = 142) AS p90_successful_delay
    FROM lead_delays
)

SELECT
    leads_count,
    purchases_count,
    ROUND(CAST(median_delay AS NUMERIC), 2) AS median_days,
    ROUND(CAST(p90_delay AS NUMERIC), 2) AS p90_days,
    ROUND(CAST(p90_successful_delay AS NUMERIC), 2)
        AS p90_days_successful_leads
FROM delay_summary;


-- 6. Empirical cumulative distribution of time to lead creation.
WITH paid_sessions AS (
    SELECT
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),

attributed_leads AS (
    SELECT DISTINCT ON (l.lead_id)
        s.visitor_id,
        s.visit_date,
        s.utm_source,
        s.utm_medium,
        s.utm_campaign,
        l.lead_id,
        l.created_at,
        l.amount,
        l.status_id,
        CASE l.closing_reason
            WHEN 'successful_sale' THEN 'Успешная продажа'
            WHEN 'not_realized' THEN 'Не реализовано'
            WHEN 'in_progress' THEN 'В работе'
        END AS closing_reason
    FROM paid_sessions AS s
    INNER JOIN leads AS l
        ON
            s.visitor_id = l.visitor_id
            AND s.visit_date <= l.created_at
    ORDER BY
        l.lead_id ASC,
        s.visit_date DESC,
        s.utm_source ASC,
        s.utm_medium ASC,
        s.utm_campaign ASC
),

lead_delays AS (
    SELECT
        lead_id,
        EXTRACT(EPOCH FROM (created_at - visit_date)) / 86400.0 AS delay_days
    FROM attributed_leads
    WHERE
        visit_date >= DATE '2023-06-01'
        AND visit_date < DATE '2023-07-01'
)

SELECT
    g.day_number,
    COUNT(d.lead_id) FILTER (WHERE d.delay_days <= g.day_number) AS leads_count,
    ROUND(
        100.0 * COUNT(d.lead_id) FILTER (WHERE d.delay_days <= g.day_number)
        / NULLIF(COUNT(d.lead_id), 0), 2
    ) AS cumulative_pct
FROM GENERATE_SERIES(0, 30) AS g (day_number)
CROSS JOIN lead_delays AS d
GROUP BY g.day_number
ORDER BY g.day_number;


-- 7. Attribution coverage and concentration on the first day.
WITH lead_visits AS (
    SELECT
        l.lead_id,
        l.status_id,
        l.amount,
        MAX(s.visit_date) AS last_visit,
        MAX(s.visit_date) FILTER (
            WHERE s.medium IN (
                'cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social'
            )
        ) AS last_paid_visit
    FROM leads AS l
    LEFT JOIN sessions AS s
        ON
            l.visitor_id = s.visitor_id
            AND l.created_at >= s.visit_date
    WHERE
        l.created_at >= DATE '2023-06-01'
        AND l.created_at < DATE '2023-07-01'
    GROUP BY
        l.lead_id,
        l.status_id,
        l.amount
),

classified AS (
    SELECT
        lead_id,
        status_id,
        amount,
        CASE
            WHEN last_visit IS NULL THEN 'no_prior_visits'
            WHEN last_paid_visit IS NULL THEN 'no_paid_visits'
            WHEN CAST(last_paid_visit AS DATE) = DATE '2023-06-01'
                THEN 'first_day'
            ELSE 'other_paid_days'
        END AS category
    FROM lead_visits
)

SELECT
    category,
    COUNT(*) AS leads_count,
    COUNT(*) FILTER (WHERE status_id = 142) AS purchases_count,
    SUM(amount) FILTER (WHERE status_id = 142) AS revenue
FROM classified
GROUP BY category
ORDER BY leads_count DESC;


-- 8. Independent check of audience totals.
SELECT
    COUNT(*) AS visits_count,
    COUNT(DISTINCT visitor_id) AS unique_visitors
FROM sessions
WHERE
    visit_date >= DATE '2023-06-01'
    AND visit_date < DATE '2023-07-01';


-- 9. Correlation diagnostics. Organic-only values require a live check.
WITH daily_sessions AS (
    SELECT
        CAST(visit_date AS DATE) AS event_date,
        COUNT(*) AS sessions_count,
        COUNT(*) FILTER (
            WHERE medium IN (
                'cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social'
            )
        ) AS paid_sessions,
        COUNT(*) FILTER (WHERE medium = 'organic') AS organic_sessions
    FROM sessions
    WHERE
        visit_date >= DATE '2023-06-01'
        AND visit_date < DATE '2023-07-01'
    GROUP BY CAST(visit_date AS DATE)
),

daily_ads AS (
    SELECT
        CAST(campaign_date AS DATE) AS event_date,
        daily_spent
    FROM ya_ads

    UNION ALL

    SELECT
        CAST(campaign_date AS DATE) AS event_date,
        daily_spent
    FROM vk_ads
),

daily_costs AS (
    SELECT
        event_date,
        SUM(daily_spent) AS total_cost
    FROM daily_ads
    GROUP BY event_date
)

SELECT
    COUNT(*) AS days_count,
    ROUND(
        CAST(
            CORR(s.paid_sessions, s.sessions_count - s.paid_sessions)
            AS NUMERIC
        ), 4
    ) AS corr_paid_nonpaid,
    ROUND(CAST(CORR(s.paid_sessions, s.organic_sessions) AS NUMERIC), 4)
        AS corr_paid_organic,
    ROUND(CAST(CORR(c.total_cost, s.organic_sessions) AS NUMERIC), 4)
        AS corr_cost_organic
FROM daily_sessions AS s
LEFT JOIN daily_costs AS c
    ON s.event_date = c.event_date;


-- 10. Independent check of advertising costs.
SELECT
    'yandex' AS utm_source,
    COUNT(*) AS records_count,
    SUM(daily_spent) AS total_cost
FROM ya_ads
WHERE
    campaign_date >= DATE '2023-06-01'
    AND campaign_date < DATE '2023-07-01'

UNION ALL

SELECT
    'vk' AS utm_source,
    COUNT(*) AS records_count,
    SUM(daily_spent) AS total_cost
FROM vk_ads
WHERE
    campaign_date >= DATE '2023-06-01'
    AND campaign_date < DATE '2023-07-01';


-- 11. Daily session and lead creation counts (not actual closing dates).
WITH daily_sessions AS (
    SELECT
        CAST(visit_date AS DATE) AS event_date,
        COUNT(*) AS sessions_count,
        COUNT(DISTINCT visitor_id) AS unique_visitors,
        COUNT(*) FILTER (
            WHERE medium IN (
                'cpc', 'cpm', 'cpa', 'youtube',
                'cpp', 'tg', 'social'
            )
        ) AS paid_sessions
    FROM sessions
    GROUP BY CAST(visit_date AS DATE)
),

daily_leads AS (
    SELECT
        CAST(created_at AS DATE) AS event_date,
        COUNT(*) AS leads_count,
        COUNT(*) FILTER (
            WHERE status_id = 142
        ) AS purchases_count,
        SUM(amount) FILTER (
            WHERE status_id = 142
        ) AS revenue
    FROM leads
    GROUP BY CAST(created_at AS DATE)
),

combined_daily AS (
    SELECT
        s.sessions_count,
        s.unique_visitors,
        s.paid_sessions,
        l.leads_count,
        l.purchases_count,
        l.revenue,
        COALESCE(s.event_date, l.event_date) AS event_date
    FROM daily_sessions AS s
    FULL JOIN daily_leads AS l
        ON s.event_date = l.event_date
)

SELECT
    event_date,
    sessions_count,
    unique_visitors,
    paid_sessions,
    leads_count,
    purchases_count,
    revenue
FROM combined_daily
ORDER BY event_date;
