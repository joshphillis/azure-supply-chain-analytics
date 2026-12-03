/*
  03_analysis_views.sql
  The analysis layer: five views that answer the questions a supply or
  maintenance manager actually asks. Power BI reads these views directly.

  All "today" calculations use the inventory snapshot date (as_of_date)
  instead of the real clock, so results stay the same every time you run them.

    vw_reorder_alerts       What do we need to order right now?
    vw_stockout_risk        What will run out before a new order could arrive?
    vw_vendor_scorecard     Which vendors deliver on time, and which don't?
    vw_maintenance_backlog  Where is open maintenance work piling up?
    vw_monthly_spend        What are we spending, by month and category?
*/

/* ------------------------------------------------------------------------
   1. Reorder alerts
   Any part at any site whose stock is below its reorder point.
   Suggested order = enough to refill to max stock.
------------------------------------------------------------------------ */
CREATE OR ALTER VIEW reporting.vw_reorder_alerts AS
SELECT
    s.site_name,
    p.part_id,
    p.part_name,
    p.category,
    i.qty_on_hand,
    i.reorder_point,
    i.max_stock - i.qty_on_hand                         AS suggested_order_qty,
    (i.max_stock - i.qty_on_hand) * p.unit_cost         AS estimated_order_cost,
    v.vendor_name,
    v.promised_lead_time_days,
    CASE WHEN i.qty_on_hand = 0 THEN 'Out of stock'
         ELSE 'Below reorder point' END                 AS alert_level
FROM reporting.inventory i
JOIN reporting.sites   s ON s.site_id   = i.site_id
JOIN reporting.parts   p ON p.part_id   = i.part_id
JOIN reporting.vendors v ON v.vendor_id = p.primary_vendor_id
WHERE i.qty_on_hand < i.reorder_point;
GO

/* ------------------------------------------------------------------------
   2. Stockout risk
   Days of supply = stock on hand / average daily usage over the last 90 days.
   If that's shorter than the vendor's lead time, the part will run out
   before a new order could arrive. Only sites with usage (maintenance shops)
   can be measured.
------------------------------------------------------------------------ */
CREATE OR ALTER VIEW reporting.vw_stockout_risk AS
WITH as_of AS (
    SELECT MAX(as_of_date) AS as_of_date FROM reporting.inventory
),
usage_90d AS (
    SELECT wo.site_id,
           wo.part_id,
           SUM(wo.qty_required) / 90.0 AS avg_daily_usage
    FROM reporting.work_orders wo
    CROSS JOIN as_of
    WHERE wo.opened_date >  DATEADD(DAY, -90, as_of.as_of_date)
      AND wo.opened_date <= as_of.as_of_date
    GROUP BY wo.site_id, wo.part_id
)
SELECT
    s.site_name,
    p.part_id,
    p.part_name,
    i.qty_on_hand,
    CAST(u.avg_daily_usage AS DECIMAL(8,2))                       AS avg_daily_usage,
    CAST(i.qty_on_hand / u.avg_daily_usage AS DECIMAL(8,1))       AS days_of_supply,
    v.promised_lead_time_days,
    CASE
        WHEN i.qty_on_hand / u.avg_daily_usage < v.promised_lead_time_days     THEN 'High'
        WHEN i.qty_on_hand / u.avg_daily_usage < v.promised_lead_time_days * 2 THEN 'Medium'
        ELSE 'Low'
    END                                                           AS stockout_risk
FROM reporting.inventory i
JOIN usage_90d         u ON u.site_id   = i.site_id AND u.part_id = i.part_id
JOIN reporting.sites   s ON s.site_id   = i.site_id
JOIN reporting.parts   p ON p.part_id   = i.part_id
JOIN reporting.vendors v ON v.vendor_id = p.primary_vendor_id
WHERE u.avg_daily_usage > 0;
GO

/* ------------------------------------------------------------------------
   3. Vendor scorecard
   On-time rate and average lateness, based on received purchase orders.
------------------------------------------------------------------------ */
CREATE OR ALTER VIEW reporting.vw_vendor_scorecard AS
SELECT
    v.vendor_name,
    COUNT(*)                                                        AS orders_received,
    SUM(po.qty_ordered * po.unit_cost)                              AS total_spend,
    CAST(AVG(CASE WHEN po.received_date <= po.promised_date THEN 1.0 ELSE 0.0 END)
         AS DECIMAL(5,3))                                           AS on_time_rate,
    v.target_on_time_rate,
    v.promised_lead_time_days,
    CAST(AVG(CAST(DATEDIFF(DAY, po.order_date, po.received_date) AS DECIMAL(8,2)))
         AS DECIMAL(6,1))                                           AS actual_avg_lead_time_days,
    CAST(AVG(CASE WHEN po.received_date > po.promised_date
                  THEN CAST(DATEDIFF(DAY, po.promised_date, po.received_date) AS DECIMAL(8,2)) END)
         AS DECIMAL(6,1))                                           AS avg_days_late_when_late
FROM reporting.purchase_orders po
JOIN reporting.vendors v ON v.vendor_id = po.vendor_id
WHERE po.received_date IS NOT NULL
GROUP BY v.vendor_name, v.target_on_time_rate, v.promised_lead_time_days;
GO

/* ------------------------------------------------------------------------
   4. Maintenance backlog
   Open work orders by site and priority, with how long they've been open.
------------------------------------------------------------------------ */
CREATE OR ALTER VIEW reporting.vw_maintenance_backlog AS
WITH as_of AS (
    SELECT MAX(as_of_date) AS as_of_date FROM reporting.inventory
),
open_wo AS (
    SELECT wo.site_id,
           wo.priority,
           DATEDIFF(DAY, wo.opened_date, as_of.as_of_date) AS days_open
    FROM reporting.work_orders wo
    CROSS JOIN as_of
    WHERE wo.status = 'Open'
)
SELECT
    s.site_name,
    o.priority,
    COUNT(*)                                          AS open_work_orders,
    SUM(CASE WHEN o.days_open <= 7  THEN 1 ELSE 0 END) AS open_0_7_days,
    SUM(CASE WHEN o.days_open BETWEEN 8 AND 30 THEN 1 ELSE 0 END) AS open_8_30_days,
    SUM(CASE WHEN o.days_open > 30  THEN 1 ELSE 0 END) AS open_over_30_days,
    AVG(o.days_open)                                  AS avg_days_open
FROM open_wo o
JOIN reporting.sites s ON s.site_id = o.site_id
GROUP BY s.site_name, o.priority;
GO

/* ------------------------------------------------------------------------
   5. Monthly spend
   Purchase order spend by order month and part category.
------------------------------------------------------------------------ */
CREATE OR ALTER VIEW reporting.vw_monthly_spend AS
SELECT
    DATEFROMPARTS(YEAR(po.order_date), MONTH(po.order_date), 1) AS order_month,
    p.category,
    COUNT(*)                                                    AS purchase_orders,
    SUM(po.qty_ordered * po.unit_cost)                          AS spend
FROM reporting.purchase_orders po
JOIN reporting.parts p ON p.part_id = po.part_id
GROUP BY DATEFROMPARTS(YEAR(po.order_date), MONTH(po.order_date), 1), p.category;
GO
