/*
  02_load_reporting.sql
  Creates reporting.usp_load_reporting, which Data Factory calls after the
  staging tables are loaded. It rebuilds the reporting tables from staging:

    1. Empty the reporting tables (facts first, because they reference the dimensions).
    2. Convert the text columns from staging into proper types.
       TRY_CAST returns NULL instead of failing on a bad value, so one bad row
       can't stop the whole load; rows missing a key are skipped.
    3. Do it all in one transaction: either every table loads, or nothing changes.
*/

CREATE OR ALTER PROCEDURE reporting.usp_load_reporting
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;  -- any error rolls back the whole transaction

    BEGIN TRANSACTION;

    -- 1. Clear reporting tables: facts first, then the tables they point to.
    DELETE FROM reporting.purchase_orders;
    DELETE FROM reporting.work_orders;
    DELETE FROM reporting.inventory;
    DELETE FROM reporting.parts;
    DELETE FROM reporting.vendors;
    DELETE FROM reporting.sites;

    -- 2. Dimensions: the "who/what/where" tables.
    INSERT INTO reporting.sites (site_id, site_name, site_type, state)
    SELECT TRIM(site_id), TRIM(site_name), TRIM(site_type), TRIM(state)
    FROM staging.sites
    WHERE NULLIF(TRIM(site_id), '') IS NOT NULL;

    INSERT INTO reporting.vendors (vendor_id, vendor_name, promised_lead_time_days, target_on_time_rate)
    SELECT TRIM(vendor_id), TRIM(vendor_name),
           TRY_CAST(promised_lead_time_days AS INT),
           TRY_CAST(target_on_time_rate AS DECIMAL(4,2))
    FROM staging.vendors
    WHERE NULLIF(TRIM(vendor_id), '') IS NOT NULL;

    INSERT INTO reporting.parts (part_id, part_name, category, primary_vendor_id, unit_cost)
    SELECT TRIM(part_id), TRIM(part_name), TRIM(category), TRIM(primary_vendor_id),
           TRY_CAST(unit_cost AS DECIMAL(10,2))
    FROM staging.parts
    WHERE NULLIF(TRIM(part_id), '') IS NOT NULL;

    -- 3. Facts: the events and stock levels.
    INSERT INTO reporting.inventory (site_id, part_id, qty_on_hand, reorder_point, max_stock, as_of_date)
    SELECT TRIM(site_id), TRIM(part_id),
           TRY_CAST(qty_on_hand AS INT),
           TRY_CAST(reorder_point AS INT),
           TRY_CAST(max_stock AS INT),
           TRY_CAST(as_of_date AS DATE)
    FROM staging.inventory
    WHERE NULLIF(TRIM(site_id), '') IS NOT NULL
      AND NULLIF(TRIM(part_id), '') IS NOT NULL;

    INSERT INTO reporting.work_orders (work_order_id, site_id, unit_id, work_order_type, priority,
                                       part_id, qty_required, opened_date, closed_date, status)
    SELECT TRIM(work_order_id), TRIM(site_id), TRIM(unit_id), TRIM(work_order_type), TRIM(priority),
           TRIM(part_id),
           TRY_CAST(qty_required AS INT),
           TRY_CAST(opened_date AS DATE),
           TRY_CAST(NULLIF(TRIM(closed_date), '') AS DATE),   -- open work orders have no close date
           TRIM(status)
    FROM staging.work_orders
    WHERE NULLIF(TRIM(work_order_id), '') IS NOT NULL;

    INSERT INTO reporting.purchase_orders (po_id, vendor_id, site_id, part_id, qty_ordered, unit_cost,
                                           order_date, promised_date, received_date, status)
    SELECT TRIM(po_id), TRIM(vendor_id), TRIM(site_id), TRIM(part_id),
           TRY_CAST(qty_ordered AS INT),
           TRY_CAST(unit_cost AS DECIMAL(10,2)),
           TRY_CAST(order_date AS DATE),
           TRY_CAST(promised_date AS DATE),
           TRY_CAST(NULLIF(TRIM(received_date), '') AS DATE), -- open POs haven't arrived yet
           TRIM(status)
    FROM staging.purchase_orders
    WHERE NULLIF(TRIM(po_id), '') IS NOT NULL;

    COMMIT TRANSACTION;
END;
GO
