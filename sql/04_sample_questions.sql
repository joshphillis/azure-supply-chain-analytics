/*
  04_sample_questions.sql
  Quick answers from the analysis views. Run after the pipeline has loaded data.
*/

-- What do we need to order right now? (most expensive first)
SELECT TOP 10 site_name, part_name, qty_on_hand, reorder_point, suggested_order_qty,
       estimated_order_cost, vendor_name, alert_level
FROM reporting.vw_reorder_alerts
ORDER BY estimated_order_cost DESC;

-- What will run out before a new order could arrive?
SELECT site_name, part_name, qty_on_hand, days_of_supply, promised_lead_time_days, stockout_risk
FROM reporting.vw_stockout_risk
WHERE stockout_risk = 'High'
ORDER BY days_of_supply;

-- Which vendors miss their delivery targets?
SELECT vendor_name, orders_received, on_time_rate, target_on_time_rate,
       actual_avg_lead_time_days, promised_lead_time_days, avg_days_late_when_late
FROM reporting.vw_vendor_scorecard
ORDER BY on_time_rate;

-- Where is maintenance work piling up?
SELECT site_name, priority, open_work_orders, open_over_30_days, avg_days_open
FROM reporting.vw_maintenance_backlog
ORDER BY open_over_30_days DESC, open_work_orders DESC;

-- Spend by month, all categories combined
SELECT order_month, SUM(spend) AS spend
FROM reporting.vw_monthly_spend
GROUP BY order_month
ORDER BY order_month;
