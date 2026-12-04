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

attributed_leads AS (
    SELECT
        v.visitor_id,
        v.visit_date,
        v.utm_source,
        v.utm_medium,
        v.utm_campaign,
        l.lead_id,
        l.created_at,
        l.amount,
        l.status_id,
        l.closing_reason
    FROM last_paid_visits AS v
    INNER JOIN leads AS l
        ON
            v.visitor_id = l.visitor_id
            AND v.visit_date <= l.created_at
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
