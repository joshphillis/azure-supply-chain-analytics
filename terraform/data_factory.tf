# Step 3: Azure Data Factory — loads the raw CSVs into SQL staging tables,
# then calls a stored procedure that cleans the data into the reporting tables.
# Data Factory signs in to storage and SQL with its managed identity: no passwords.

locals {
  # One entry per CSV file / staging table.
  tables = ["sites", "vendors", "parts", "inventory", "work_orders", "purchase_orders"]
}

resource "azurerm_data_factory" "main" {
  name                = "adf-${local.name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# Data Factory may read the raw files.
resource "azurerm_role_assignment" "adf_blob_reader" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_data_factory.main.identity[0].principal_id
}

# ---------- Linked services (connections) ----------

resource "azurerm_data_factory_linked_service_data_lake_storage_gen2" "lake" {
  name                 = "ls_datalake"
  data_factory_id      = azurerm_data_factory.main.id
  url                  = azurerm_storage_account.lake.primary_dfs_endpoint
  use_managed_identity = true
}

resource "azurerm_data_factory_linked_service_azure_sql_database" "sql" {
  name                 = "ls_sql"
  data_factory_id      = azurerm_data_factory.main.id
  connection_string    = "Integrated Security=False;Encrypt=True;Connection Timeout=60;Data Source=tcp:${azurerm_mssql_server.main.fully_qualified_domain_name},1433;Initial Catalog=${azurerm_mssql_database.main.name}"
  use_managed_identity = true
}

# ---------- Datasets: one CSV source and one SQL staging table per file ----------

resource "azurerm_data_factory_dataset_delimited_text" "csv" {
  for_each            = toset(local.tables)
  name                = "ds_csv_${each.key}"
  data_factory_id     = azurerm_data_factory.main.id
  linked_service_name = azurerm_data_factory_linked_service_data_lake_storage_gen2.lake.name

  azure_blob_fs_location {
    file_system = azurerm_storage_container.raw.name
    filename    = "${each.key}.csv"
  }

  column_delimiter    = ","
  row_delimiter       = "\r\n" # generate_data.py writes Windows-style line endings on every OS
  quote_character     = "\""
  escape_character    = "\\"
  first_row_as_header = true
  encoding            = "UTF-8"
}

resource "azurerm_data_factory_dataset_azure_sql_table" "staging" {
  for_each          = toset(local.tables)
  name              = "ds_sql_staging_${each.key}"
  data_factory_id   = azurerm_data_factory.main.id
  linked_service_id = azurerm_data_factory_linked_service_azure_sql_database.sql.id
  schema            = "staging"
  table             = each.key
}

# ---------- Pipeline ----------
# Six copy activities run in parallel (each empties its staging table first),
# then the stored procedure rebuilds the reporting tables once all six succeed.

resource "azurerm_data_factory_pipeline" "load" {
  name            = "pl_load_supply_chain"
  data_factory_id = azurerm_data_factory.main.id
  description     = "Load raw CSVs into staging, then rebuild the reporting tables."

  activities_json = jsonencode(concat(
    [for t in local.tables : {
      name    = "Copy_${t}"
      type    = "Copy"
      inputs  = [{ referenceName = "ds_csv_${t}", type = "DatasetReference" }]
      outputs = [{ referenceName = "ds_sql_staging_${t}", type = "DatasetReference" }]
      policy  = { timeout = "0.00:30:00", retry = 1, retryIntervalInSeconds = 60 }
      typeProperties = {
        source = {
          type          = "DelimitedTextSource"
          storeSettings = { type = "AzureBlobFSReadSettings", recursive = false }
          formatSettings = { type = "DelimitedTextReadSettings" }
        }
        sink = {
          type           = "AzureSqlSink"
          preCopyScript  = "TRUNCATE TABLE staging.${t}"
          writeBehavior  = "insert"
        }
        enableStaging = false
      }
    }],
    [{
      name      = "Load_reporting"
      type      = "SqlServerStoredProcedure"
      dependsOn = [for t in local.tables : { activity = "Copy_${t}", dependencyConditions = ["Succeeded"] }]
      linkedServiceName = {
        referenceName = azurerm_data_factory_linked_service_azure_sql_database.sql.name
        type          = "LinkedServiceReference"
      }
      policy = { timeout = "0.00:30:00", retry = 1, retryIntervalInSeconds = 60 }
      typeProperties = {
        storedProcedureName = "[reporting].[usp_load_reporting]"
      }
    }]
  ))

  depends_on = [
    azurerm_data_factory_dataset_delimited_text.csv,
    azurerm_data_factory_dataset_azure_sql_table.staging,
  ]
}
