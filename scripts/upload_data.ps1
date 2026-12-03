# Uploads the generated CSVs to the data lake's "raw" container.
# Run from the repo root after `python data/generate_data.py` and `terraform apply`.
# Uses your own Azure sign-in (az login), not a storage key.

$ErrorActionPreference = "Stop"

$account = terraform -chdir=terraform output -raw storage_account_name
$container = terraform -chdir=terraform output -raw raw_container_name

Write-Host "Uploading data/output/*.csv to $account/$container ..."
az storage blob upload-batch `
    --account-name $account `
    --destination $container `
    --source data/output `
    --pattern "*.csv" `
    --auth-mode login `
    --overwrite `
    --output none

az storage blob list --account-name $account --container-name $container --auth-mode login `
    --query "[].{file:name, bytes:properties.contentLength}" -o table
