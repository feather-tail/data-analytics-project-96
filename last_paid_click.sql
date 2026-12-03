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
)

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
FROM attribution
ORDER BY
    amount DESC NULLS LAST,
    visit_date ASC,
    utm_source ASC,
    utm_medium ASC,
    utm_campaign ASC;
