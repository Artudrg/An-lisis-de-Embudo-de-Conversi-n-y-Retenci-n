-- Fechas= TRY_CONVERT(datetime2, event_date)
-- Montos= TRY_CONVERT(decimal(10,2), amount)
-- Tasas= ROUND(valor * 100.0 / NULLIF(total, 0), 2)
-- Promedios= ROUND(AVG(...), 2)
-- WHERE base= TRY_CONVERT(datetime2, event_date) IS NOT NULL

SELECT TOP 1000 *
FROM user_events.dbo.user_events;

-- 1. EMBUDO GENERAL

;WITH etapas_embudo AS (
    SELECT
        COUNT(DISTINCT CASE WHEN event_type = 'page_view' THEN user_id END) AS etapa_1_visitas,
        COUNT(DISTINCT CASE WHEN event_type = 'add_to_cart' THEN user_id END) AS etapa_2_carrito,
        COUNT(DISTINCT CASE WHEN event_type = 'checkout_start' THEN user_id END) AS etapa_3_checkout,
        COUNT(DISTINCT CASE WHEN event_type = 'payment_info' THEN user_id END) AS etapa_4_pago,
        COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN user_id END) AS etapa_5_compra
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
)

SELECT
    etapa_1_visitas,
    etapa_2_carrito,
    ROUND(etapa_2_carrito * 100.0 / NULLIF(etapa_1_visitas, 0), 2) AS tasa_visita_a_carrito,
    etapa_3_checkout,
    ROUND(etapa_3_checkout * 100.0 / NULLIF(etapa_2_carrito, 0), 2) AS tasa_carrito_a_checkout,
    etapa_4_pago,
    ROUND(etapa_4_pago * 100.0 / NULLIF(etapa_3_checkout, 0), 2) AS tasa_checkout_a_pago,
    etapa_5_compra,
    ROUND(etapa_5_compra * 100.0 / NULLIF(etapa_4_pago, 0), 2) AS tasa_pago_a_compra,
    ROUND(etapa_5_compra * 100.0 / NULLIF(etapa_1_visitas, 0), 2) AS tasa_conversion_total
FROM etapas_embudo;


-- 2. EMBUDO POR FUENTE DE TRÁFICO

;WITH embudo_por_fuente AS (
    SELECT
        traffic_source,
        COUNT(DISTINCT CASE WHEN event_type = 'page_view' THEN user_id END) AS visitas,
        COUNT(DISTINCT CASE WHEN event_type = 'add_to_cart' THEN user_id END) AS carritos,
        COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN user_id END) AS compras
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
    GROUP BY traffic_source
)

SELECT
    traffic_source,
    visitas,
    carritos,
    compras,
    ROUND(carritos * 100.0 / NULLIF(visitas, 0), 2) AS tasa_carrito,
    ROUND(compras * 100.0 / NULLIF(visitas, 0), 2) AS tasa_compra,
    ROUND(compras * 100.0 / NULLIF(carritos, 0), 2) AS tasa_carrito_a_compra
FROM embudo_por_fuente
ORDER BY compras DESC;


-- 3. TIEMPO DE RECORRIDO DEL USUARIO

;WITH recorrido_usuario AS (
    SELECT
        user_id,
        MIN(CASE WHEN event_type = 'page_view' THEN TRY_CONVERT(datetime2, event_date) END) AS tiempo_visita,
        MIN(CASE WHEN event_type = 'add_to_cart' THEN TRY_CONVERT(datetime2, event_date) END) AS tiempo_carrito,
        MIN(CASE WHEN event_type = 'purchase' THEN TRY_CONVERT(datetime2, event_date) END) AS tiempo_compra
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
    GROUP BY user_id
    HAVING MIN(CASE WHEN event_type = 'purchase' THEN event_date END) IS NOT NULL
)

SELECT
    COUNT(*) AS usuarios_convertidos,
    ROUND(AVG(DATEDIFF(MINUTE, tiempo_visita, tiempo_carrito)), 2) AS tiempo_promedio_a_carrito,
    ROUND(AVG(DATEDIFF(MINUTE, tiempo_carrito, tiempo_compra)), 2) AS tiempo_promedio_a_compra,
    ROUND(AVG(DATEDIFF(MINUTE, tiempo_visita, tiempo_compra)), 2) AS tiempo_total_promedio
FROM recorrido_usuario;


-- 4. INGRESOS Y MÉTRICAS DE VALOR

;WITH ingresos_embudo AS (
    SELECT
        COUNT(DISTINCT CASE WHEN event_type = 'page_view' THEN user_id END) AS total_visitantes,
        COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN user_id END) AS total_compradores,
        SUM(CASE WHEN event_type = 'purchase' THEN TRY_CONVERT(decimal(10,2), amount) END) AS ingresos_totales,
        COUNT(CASE WHEN event_type = 'purchase' THEN 1 END) AS total_ordenes
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
)

SELECT
    total_visitantes,
    total_compradores,
    total_ordenes,
    ingresos_totales,
    ROUND(ingresos_totales / NULLIF(total_ordenes, 0), 2) AS valor_promedio_orden,
    ROUND(ingresos_totales / NULLIF(total_visitantes, 0), 2) AS ingreso_por_visitante,
    ROUND(ingresos_totales / NULLIF(total_compradores, 0), 2) AS ingreso_por_comprador
FROM ingresos_embudo;


-- 5. COHORTES POR MES DE PRIMERA VISITA

;WITH primera_visita AS (
    SELECT
        user_id,
        MIN(TRY_CONVERT(datetime2, event_date)) AS primera_fecha
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
    GROUP BY user_id
),

actividad_usuario AS (
    SELECT
        e.user_id,
        FORMAT(p.primera_fecha, 'yyyy-MM') AS cohorte,
        FORMAT(TRY_CONVERT(datetime2, e.event_date), 'yyyy-MM') AS mes_actividad
    FROM user_events.dbo.user_events e
    JOIN primera_visita p ON e.user_id = p.user_id
    WHERE TRY_CONVERT(datetime2, e.event_date) IS NOT NULL
)

SELECT
    cohorte,
    mes_actividad,
    COUNT(DISTINCT user_id) AS usuarios_activos
FROM actividad_usuario
GROUP BY cohorte, mes_actividad
ORDER BY cohorte, mes_actividad;


-- 6. RETENCIÓN POR DÍAS DESDE PRIMERA VISITA

;WITH primera_visita AS (
    SELECT
        user_id,
        MIN(TRY_CONVERT(datetime2, event_date)) AS primera_fecha
    FROM user_events.dbo.user_events
    WHERE TRY_CONVERT(datetime2, event_date) IS NOT NULL
    GROUP BY user_id
),

actividad AS (
    SELECT
        e.user_id,
        DATEDIFF(DAY, p.primera_fecha, TRY_CONVERT(datetime2, e.event_date)) AS dias_desde_primera
    FROM user_events.dbo.user_events e
    JOIN primera_visita p ON e.user_id = p.user_id
    WHERE TRY_CONVERT(datetime2, e.event_date) IS NOT NULL
)

SELECT
    dias_desde_primera,
    COUNT(DISTINCT user_id) AS usuarios_activos
FROM actividad
GROUP BY dias_desde_primera
ORDER BY dias_desde_primera;


-- 7. CUSTOMER LIFETIME VALUE (CLV)

;WITH valor_cliente AS (
    SELECT
        user_id,
        SUM(TRY_CONVERT(decimal(10,2), amount)) AS ingresos_cliente
    FROM user_events.dbo.user_events
    WHERE event_type = 'purchase'
    AND TRY_CONVERT(datetime2, event_date) IS NOT NULL
    GROUP BY user_id
)

SELECT
    COUNT(user_id) AS total_clientes,
    ROUND(AVG(ingresos_cliente), 2) AS clv_promedio,
    SUM(ingresos_cliente) AS ingresos_totales
FROM valor_cliente;