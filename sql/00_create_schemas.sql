/*
  00_create_schemas.sql
  Creates the two layers of the database:
    staging   - raw copies of the CSV files, loaded by Data Factory as text
    reporting - clean, typed tables that the analysis queries and Power BI use

  Safe to re-run: it drops and recreates the tables.
*/

IF SCHEMA_ID('staging') IS NULL EXEC('CREATE SCHEMA staging');
IF SCHEMA_ID('reporting') IS NULL EXEC('CREATE SCHEMA reporting');
GO

/* ---------- staging: everything lands as text, exactly as in the CSV ---------- */

DROP TABLE IF EXISTS staging.sites;
CREATE TABLE staging.sites (
    site_id   NVARCHAR(20),
    site_name NVARCHAR(100),
    site_type NVARCHAR(50),
    state     NVARCHAR(10)
);

DROP TABLE IF EXISTS staging.vendors;
CREATE TABLE staging.vendors (
    vendor_id               NVARCHAR(20),
    vendor_name             NVARCHAR(100),
    promised_lead_time_days NVARCHAR(20),
    target_on_time_rate     NVARCHAR(20)
);

DROP TABLE IF EXISTS staging.parts;
CREATE TABLE staging.parts (
    part_id           NVARCHAR(20),
    part_name         NVARCHAR(100),
    category          NVARCHAR(50),
    primary_vendor_id NVARCHAR(20),
    unit_cost         NVARCHAR(20)
);

DROP TABLE IF EXISTS staging.inventory;
CREATE TABLE staging.inventory (
    site_id       NVARCHAR(20),
    part_id       NVARCHAR(20),
    qty_on_hand   NVARCHAR(20),
    reorder_point NVARCHAR(20),
    max_stock     NVARCHAR(20),
    as_of_date    NVARCHAR(20)
);

DROP TABLE IF EXISTS staging.work_orders;
CREATE TABLE staging.work_orders (
    work_order_id   NVARCHAR(20),
    site_id         NVARCHAR(20),
    unit_id         NVARCHAR(20),
    work_order_type NVARCHAR(30),
    priority        NVARCHAR(20),
    part_id         NVARCHAR(20),
    qty_required    NVARCHAR(20),
    opened_date     NVARCHAR(20),
    closed_date     NVARCHAR(20),
    status          NVARCHAR(20)
);

DROP TABLE IF EXISTS staging.purchase_orders;
CREATE TABLE staging.purchase_orders (
    po_id         NVARCHAR(20),
    vendor_id     NVARCHAR(20),
    site_id       NVARCHAR(20),
    part_id       NVARCHAR(20),
    qty_ordered   NVARCHAR(20),
    unit_cost     NVARCHAR(20),
    order_date    NVARCHAR(20),
    promised_date NVARCHAR(20),
    received_date NVARCHAR(20),
    status        NVARCHAR(20)
);
GO

/* ---------- reporting: typed tables with keys (fact tables dropped first) ---------- */

DROP TABLE IF EXISTS reporting.purchase_orders;
DROP TABLE IF EXISTS reporting.work_orders;
DROP TABLE IF EXISTS reporting.inventory;
DROP TABLE IF EXISTS reporting.parts;
DROP TABLE IF EXISTS reporting.vendors;
DROP TABLE IF EXISTS reporting.sites;

CREATE TABLE reporting.sites (
    site_id   VARCHAR(10)  NOT NULL PRIMARY KEY,
    site_name VARCHAR(100) NOT NULL,
    site_type VARCHAR(50)  NOT NULL,
    state     CHAR(2)      NOT NULL
);

CREATE TABLE reporting.vendors (
    vendor_id               VARCHAR(10)  NOT NULL PRIMARY KEY,
    vendor_name             VARCHAR(100) NOT NULL,
    promised_lead_time_days INT          NOT NULL,
    target_on_time_rate     DECIMAL(4,2) NOT NULL
);

CREATE TABLE reporting.parts (
    part_id           VARCHAR(10)   NOT NULL PRIMARY KEY,
    part_name         VARCHAR(100)  NOT NULL,
    category          VARCHAR(50)   NOT NULL,
    primary_vendor_id VARCHAR(10)   NOT NULL REFERENCES reporting.vendors(vendor_id),
    unit_cost         DECIMAL(10,2) NOT NULL
);

CREATE TABLE reporting.inventory (
    site_id       VARCHAR(10) NOT NULL REFERENCES reporting.sites(site_id),
    part_id       VARCHAR(10) NOT NULL REFERENCES reporting.parts(part_id),
    qty_on_hand   INT         NOT NULL,
    reorder_point INT         NOT NULL,
    max_stock     INT         NOT NULL,
    as_of_date    DATE        NOT NULL,
    CONSTRAINT pk_inventory PRIMARY KEY (site_id, part_id)
);

CREATE TABLE reporting.work_orders (
    work_order_id   VARCHAR(10) NOT NULL PRIMARY KEY,
    site_id         VARCHAR(10) NOT NULL REFERENCES reporting.sites(site_id),
    unit_id         VARCHAR(20) NOT NULL,
    work_order_type VARCHAR(30) NOT NULL,
    priority        VARCHAR(20) NOT NULL,
    part_id         VARCHAR(10) NOT NULL REFERENCES reporting.parts(part_id),
    qty_required    INT         NOT NULL,
    opened_date     DATE        NOT NULL,
    closed_date     DATE        NULL,
    status          VARCHAR(20) NOT NULL
);

CREATE TABLE reporting.purchase_orders (
    po_id         VARCHAR(10)   NOT NULL PRIMARY KEY,
    vendor_id     VARCHAR(10)   NOT NULL REFERENCES reporting.vendors(vendor_id),
    site_id       VARCHAR(10)   NOT NULL REFERENCES reporting.sites(site_id),
    part_id       VARCHAR(10)   NOT NULL REFERENCES reporting.parts(part_id),
    qty_ordered   INT           NOT NULL,
    unit_cost     DECIMAL(10,2) NOT NULL,
    order_date    DATE          NOT NULL,
    promised_date DATE          NOT NULL,
    received_date DATE          NULL,
    status        VARCHAR(20)   NOT NULL
);
GO
