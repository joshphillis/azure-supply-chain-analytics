# Azure Supply Chain Analytics

Turning maintenance and inventory data into decisions: which parts to reorder, which sites are at risk of a stockout, which vendors deliver late, and where the maintenance backlog is building.

An end-to-end pipeline on Azure — Terraform, Data Factory, Azure SQL and Power BI — using synthetic data modeled on fleet maintenance and military sustainment operations. Every layer runs on managed identities and Microsoft Entra ID sign-in: no passwords in the data path.

![Supply chain dashboard](docs/Dashboard.png)

## What the dashboard surfaces

The data is synthetic, but it's built with realistic problems in it: some stock below reorder points, and vendors with different reliability. The pipeline's job is to find them.

- **37 stock items across 6 sites are below their reorder point**, with **$655.8K** in suggested replenishment orders.
- **One vendor drives most of the risk.** Prairie Fleet Components accounts for **15 of the 37 reorder alerts and 56% of the reorder dollars** ($366K), and it has the **lowest on-time rate (83%)** and the **longest promised lead time (14 days)** of the five vendors. That's the vendor to renegotiate with or dual-source first.
- **5 parts at maintenance shops will run out before a new order could arrive** (days of supply shorter than the vendor's lead time).
- **496 open maintenance work orders**, spread fairly evenly across the four shops.

## Architecture

```
generate_data.py ──► Data lake (raw) ──► Data Factory ──► Azure SQL ──────────► Power BI
                     ADLS Gen2           managed         staging → reporting   read-only
                                         identity        + analysis views      Entra account

Key Vault holds the SQL admin password. Terraform deploys all Azure resources.
```

## Build plan

| Step | What | Status |
|---|---|---|
| 1 | Foundation: resource group, data lake storage, Key Vault | ✅ |
| 2 | Azure SQL (serverless, auto-pause) with staging and reporting schemas | ✅ |
| 3 | Data Factory pipeline: raw CSV → staging → reporting | ✅ |
| 4 | Analysis views in `/sql`: reorder alerts, stockout risk, vendor scorecard, maintenance backlog, monthly spend | ✅ |
| 5 | Power BI dashboard (`Reports/supply-chain-dashboard.pbix`) | ✅ |

## Repository layout

| Path | What's there |
|---|---|
| `terraform/` | All Azure resources: storage, Key Vault, Azure SQL, Data Factory (linked services, datasets, pipeline), role assignments |
| `data/generate_data.py` | Synthetic data generator (standard library only, seeded so results are reproducible) |
| `sql/` | Schemas, the staging → reporting load procedure, access grants, and the five analysis views |
| `scripts/upload_data.ps1` | Uploads the generated CSVs using your own Azure sign-in |
| `Reports/` | The Power BI dashboard |

## The data

`data/generate_data.py` creates six related CSV files: sites, vendors, parts, inventory, work orders and purchase orders. All data is synthetic and seeded, so the same command always produces the same numbers.

```bash
python data/generate_data.py            # writes to data/output/ (git-ignored)
```

## Deploy

```powershell
# 1. Infrastructure
cd terraform
cp terraform.tfvars.example terraform.tfvars   # fill in your values
# If ARM_CLIENT_ID is set in your environment, Terraform signs in as that service
# principal: set deployer_object_id to your own ID so you get admin access.
az login
terraform init
terraform apply
cd ..

# 2. Database tables and the load procedure (signed in with Microsoft Entra ID, no password)
$server = terraform -chdir=terraform output -raw sql_server_fqdn
$adf    = terraform -chdir=terraform output -raw data_factory_name
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -i sql\00_create_schemas.sql
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -i sql\02_load_reporting.sql
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -v ADF_NAME=$adf -i sql\01_grant_data_factory.sql

# 3. Data
python data/generate_data.py
.\scripts\upload_data.ps1

# 4. Run the pipeline: Data Factory Studio → pl_load_supply_chain → Add trigger → Trigger now

# 5. Analysis views, then try the sample questions
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -i sql\03_analysis_views.sql
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -i sql\04_sample_questions.sql -W

# 6. Read-only account for Power BI (Power BI requires a work or school account)
sqlcmd -S $server -d sqldb-supplychain --authentication-method ActiveDirectoryDefault -v READER_UPN=<reader@tenant.onmicrosoft.com> -i sql\05_grant_report_reader.sql
```

Then open `Reports/supply-chain-dashboard.pbix` in Power BI Desktop, point it at your server, and sign in with the reader account.

The serverless database pauses after 60 idle minutes, so the first query after a pause takes up to a minute while it wakes up.

Tear down when you're done to avoid charges: `terraform -chdir=terraform destroy`.

## Cost

Built to cost very little when idle:

- **Azure SQL (serverless):** compute is billed only while the database is active; after 60 idle minutes it pauses and you pay for storage only.
- **Data Factory:** billed per pipeline run. A run of this pipeline takes under a minute.
- **Storage and Key Vault:** a few small files and two secrets cost cents per month.

The main cost risk is leaving the database busy (for example, an open Power BI refresh schedule) so it never pauses. Check the resource group in **Cost Management** after the first few days, and run `terraform destroy` when the live environment is no longer needed.

## Security design

- **No passwords in the data path.** Data Factory reads storage and writes to SQL with its managed identity. People sign in to SQL with their own Microsoft Entra ID accounts.
- **Least privilege.** Data Factory can read the raw files, load the staging tables and run the load procedure, and nothing else. The Power BI account can only read the `reporting` schema — it can't see staging data or change anything.
- **No password sign-in to the database at all.** The SQL server runs with Microsoft Entra-only authentication. Azure requires a SQL admin login when a server is created, so Terraform generates a random password and keeps it in Key Vault as a break-glass — but it can't be used unless Entra-only authentication is deliberately turned off.
- **Secrets in Key Vault, never in code.** `terraform.tfvars`, state files and saved plans are git-ignored.

## Production vs. lab choices

This is a lab build. Where it takes a shortcut, the code says so in a comment:

- Key Vault purge protection is off, so `terraform destroy` removes everything cleanly.
- The SQL firewall allows Azure services. Production would use private endpoints and Data Factory's managed virtual network.
- Backups are locally redundant.
- Terraform state is stored on the machine that runs Terraform. Production would keep it in a remote backend (an Azure Storage container with locking), so a team can share it and it's never lost with a laptop.
- The Power BI reader account was created with the Azure CLI. Production would manage it in Terraform with the `azuread` provider, and grant access to an Entra group rather than an individual account.
- The pipeline is triggered manually. Production would add a schedule or storage-event trigger and alerting on failed runs.

## Lessons learned

**Terraform was running as a different identity than I was.** After step 2, signing in to SQL with Entra ID failed with "Login failed for user '<token-identified principal>'", and reading a Key Vault secret failed with `ForbiddenByRbac`. Comparing the caller IDs in the errors showed why: leftover `ARM_CLIENT_ID` / `ARM_CLIENT_SECRET` environment variables from an earlier project made Terraform sign in as a service principal, so `azurerm_client_config` returned that principal's ID, and the Key Vault role and SQL Entra admin went to it instead of to me. The fix separates the two identities in code: `deployer_object_id` (the human admin) gets admin access, and the Terraform identity gets only what it needs to manage the secrets it creates. No fallback to a SQL password was needed.

**Data Factory rejected the CSV datasets with an empty row delimiter.** The first pipeline run failed on all six copies with "Column Delimiter must be empty string when Row Delimiter is empty." The Terraform provider sends an empty row delimiter when the argument is omitted, rather than leaving it unset. Setting `row_delimiter` explicitly fixed every table at once.

**Power BI only accepts work or school accounts.** Both the Power BI sign-in and its Azure SQL connector refused a personal Microsoft account. Instead of falling back to the SQL admin password, the fix was a dedicated Entra ID account in the tenant with `SELECT` on the `reporting` schema only — which is the least-privilege design a reporting account should have anyway.
