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
