/*
  01_grant_data_factory.sql
  Gives Data Factory's managed identity the access it needs, and nothing more.
  Run it signed in with Microsoft Entra ID, passing the Data Factory name:

    sqlcmd -S <server> -d sqldb-supplychain --authentication-method ActiveDirectoryDefault `
           -v ADF_NAME=<data factory name> -i sql\01_grant_data_factory.sql
*/

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = '$(ADF_NAME)')
    CREATE USER [$(ADF_NAME)] FROM EXTERNAL PROVIDER;

-- Load the staging tables (TRUNCATE needs ALTER on the tables).
GRANT SELECT, INSERT, DELETE, ALTER ON SCHEMA::staging TO [$(ADF_NAME)];

-- Run the stored procedure that rebuilds the reporting tables.
GRANT EXECUTE ON SCHEMA::reporting TO [$(ADF_NAME)];
GO
