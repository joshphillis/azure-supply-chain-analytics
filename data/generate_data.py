"""
Generate synthetic supply chain data for the analytics pipeline.

Models a maintenance and sustainment operation: sites (warehouses and
maintenance shops), vendors, a parts catalog, stock levels per site,
maintenance work orders, and purchase orders.

All data is fake. Uses only the Python standard library.

Usage:
    python data/generate_data.py                 # default size, seed 42
    python data/generate_data.py --seed 7 --work-orders 5000
"""

import argparse
import csv
import random
from datetime import date, timedelta
from pathlib import Path

OUTPUT_DIR = Path(__file__).parent / "output"

SITES = [
    ("S01", "Fort Worth DC", "Distribution Center", "TX"),
    ("S02", "Dallas Fleet Shop", "Maintenance Shop", "TX"),
    ("S03", "Denton Fleet Shop", "Maintenance Shop", "TX"),
    ("S04", "Oklahoma City DC", "Distribution Center", "OK"),
    ("S05", "Tulsa Fleet Shop", "Maintenance Shop", "OK"),
    ("S06", "Wichita Fleet Shop", "Maintenance Shop", "KS"),
]

VENDORS = [
    ("V01", "Lone Star Truck Parts", 5, 0.96),
    ("V02", "Red River Industrial Supply", 9, 0.88),
    ("V03", "Prairie Fleet Components", 14, 0.81),
    ("V04", "Gulf Coast Hydraulics", 7, 0.92),
    ("V05", "Heartland Electrical Supply", 11, 0.85),
]

# (category, part names, unit cost range)
PART_TYPES = [
    ("Brakes", ["Brake Pad Set", "Brake Rotor", "Brake Chamber", "Slack Adjuster"], (40, 350)),
    ("Filters", ["Oil Filter", "Fuel Filter", "Air Filter", "Cabin Filter"], (8, 90)),
    ("Electrical", ["Alternator", "Starter Motor", "Battery Group 31", "Headlamp Assembly"], (60, 480)),
    ("Tires", ["Steer Tire 295/75R22.5", "Drive Tire 11R22.5", "Trailer Tire 11R24.5"], (280, 620)),
    ("Hydraulics", ["Hydraulic Pump", "Hydraulic Hose", "Lift Gate Cylinder"], (35, 900)),
    ("Engine", ["Water Pump", "Serpentine Belt", "Turbocharger", "Fuel Injector"], (25, 2400)),
    ("Fluids", ["Engine Oil 15W-40 (gal)", "Coolant (gal)", "DEF (2.5 gal)"], (9, 40)),
]

WORK_ORDER_TYPES = ["Preventive", "Corrective", "Inspection", "Emergency"]
PRIORITIES = ["Low", "Medium", "High", "Critical"]


def write_csv(name, header, rows):
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / f"{name}.csv"
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(header)
        writer.writerows(rows)
    print(f"  {path.name}: {len(rows):,} rows")


def build_parts(rng):
    parts = []
    n = 1
    for category, names, (low, high) in PART_TYPES:
        for name in names:
            vendor = rng.choice(VENDORS)[0]
            cost = round(rng.uniform(low, high), 2)
            parts.append((f"P{n:04d}", name, category, vendor, cost))
            n += 1
    return parts


def build_inventory(rng, parts, as_of):
    rows = []
    for site_id, *_ in SITES:
        for part_id, _, category, _, _ in parts:
            reorder_point = rng.randint(5, 40)
            # Some items deliberately sit below the reorder point so the
            # reorder and stockout queries have something to find.
            on_hand = max(0, int(rng.gauss(reorder_point * 1.6, reorder_point * 0.8)))
            rows.append((site_id, part_id, on_hand, reorder_point, reorder_point * 3, as_of.isoformat()))
    return rows


def build_work_orders(rng, parts, count, start, end):
    rows = []
    shops = [s for s in SITES if s[2] == "Maintenance Shop"]
    span = (end - start).days
    for i in range(1, count + 1):
        site_id = rng.choice(shops)[0]
        opened = start + timedelta(days=rng.randint(0, span))
        wo_type = rng.choices(WORK_ORDER_TYPES, weights=[45, 35, 15, 5])[0]
        priority = "Critical" if wo_type == "Emergency" else rng.choice(PRIORITIES[:3])
        part_id, *_ = rng.choice(parts)
        qty = rng.randint(1, 6)
        # About 15% of work orders are still open (the maintenance backlog).
        if rng.random() < 0.15 or opened > end - timedelta(days=3):
            status, closed = "Open", ""
        else:
            status = "Closed"
            closed = min(opened + timedelta(days=rng.randint(0, 12)), end).isoformat()
        rows.append((f"WO{i:06d}", site_id, f"UNIT-{rng.randint(100, 399)}", wo_type,
                     priority, part_id, qty, opened.isoformat(), closed, status))
    return rows


def build_purchase_orders(rng, parts, count, start, end):
    rows = []
    vendor_info = {v[0]: v for v in VENDORS}
    span = (end - start).days
    for i in range(1, count + 1):
        part_id, _, _, vendor_id, unit_cost = rng.choice(parts)
        _, _, promised_days, on_time_rate = vendor_info[vendor_id]
        site_id = rng.choice(SITES)[0]
        ordered = start + timedelta(days=rng.randint(0, span))
        promised = ordered + timedelta(days=promised_days)
        if rng.random() < on_time_rate:
            received = promised - timedelta(days=rng.randint(0, 2))
        else:
            received = promised + timedelta(days=rng.randint(1, 10))
        if received > end:
            status, received_str = "Open", ""
        else:
            status, received_str = "Received", received.isoformat()
        qty = rng.randint(5, 60)
        rows.append((f"PO{i:06d}", vendor_id, site_id, part_id, qty, unit_cost,
                     ordered.isoformat(), promised.isoformat(), received_str, status))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--work-orders", type=int, default=3000)
    parser.add_argument("--purchase-orders", type=int, default=1500)
    parser.add_argument("--days", type=int, default=365, help="history length in days")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    end = date(2026, 11, 30)
    start = end - timedelta(days=args.days)

    print(f"Writing synthetic data to {OUTPUT_DIR} (seed {args.seed})")
    parts = build_parts(rng)
    write_csv("sites", ["site_id", "site_name", "site_type", "state"], SITES)
    write_csv("vendors", ["vendor_id", "vendor_name", "promised_lead_time_days", "target_on_time_rate"], VENDORS)
    write_csv("parts", ["part_id", "part_name", "category", "primary_vendor_id", "unit_cost"], parts)
    write_csv("inventory", ["site_id", "part_id", "qty_on_hand", "reorder_point", "max_stock", "as_of_date"],
              build_inventory(rng, parts, end))
    write_csv("work_orders", ["work_order_id", "site_id", "unit_id", "work_order_type", "priority",
                              "part_id", "qty_required", "opened_date", "closed_date", "status"],
              build_work_orders(rng, parts, args.work_orders, start, end))
    write_csv("purchase_orders", ["po_id", "vendor_id", "site_id", "part_id", "qty_ordered", "unit_cost",
                                  "order_date", "promised_date", "received_date", "status"],
              build_purchase_orders(rng, parts, args.purchase_orders, start, end))


if __name__ == "__main__":
    main()
