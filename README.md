# Azure Supply Chain Analytics

Turning maintenance and inventory data into decisions: which parts to reorder, which sites are at risk of a stockout, which vendors deliver late, and where the maintenance backlog is building.

Built on Azure with Terraform, Azure Data Factory, Azure SQL and Power BI, using synthetic data modeled on fleet maintenance and military sustainment operations.

> **Status:** in progress. Steps 1–2 (foundation, Azure SQL) are in place.

## Architecture

```
generate_data.py ──► Blob Storage (raw) ──► Data Factory ──► Azure SQL ──► Power BI
                         (ADLS Gen2)         (ingest)       (staging +     (dashboard)
                                                             reporting)
                     Key Vault holds the SQL credentials. Terraform deploys everything.
```

## Build plan

| Step | What | Status |
|---|---|---|
| 1 | Foundation: resource group, data lake storage, Key Vault | ✅ |
| 2 | Azure SQL (serverless, auto-pause) with staging and reporting schemas | ✅ |
| 3 | Data Factory pipelines: raw CSV → staging → reporting | ⬜ |
| 4 | Analysis queries in `/sql` | ⬜ |
| 5 | Power BI dashboard | ⬜ |
| 6 | Deploy/destroy scripts, cost notes, lessons learned | ⬜ |

## The data

`data/generate_data.py` creates six related CSV files: sites, vendors, parts, inventory, work orders and purchase orders. All data is synthetic. Some inventory is deliberately below its reorder point and some vendors deliver late, so the analysis has real problems to find.

```bash
python data/generate_data.py            # writes to data/output/ (git-ignored)
```

## Deploy

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # add your subscription ID
az login
terraform init
terraform apply
```

Then create the database tables by running `sql/00_create_schemas.sql` against the database (VS Code's SQL Server extension or Azure Data Studio, signed in with Microsoft Entra ID).

The serverless database pauses after 60 idle minutes, so the first query after a pause takes up to a minute while it wakes up.

Tear down when you're done to avoid charges: `terraform destroy`.

## Production vs. lab choices

This is a lab build. Where it takes a shortcut, the code says so in a comment. For example, Key Vault purge protection is off so `terraform destroy` can remove everything cleanly.
