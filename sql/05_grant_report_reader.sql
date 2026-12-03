/*
  05_grant_report_reader.sql
  Gives a Microsoft Entra ID work account read-only access, for Power BI.
  Power BI only accepts work or school accounts, so this is a separate
  account from the admin. Run it signed in with Microsoft Entra ID:

    sqlcmd -S <server> -d sqldb-supplychain --authentication-method ActiveDirectoryDefault `
           -v READER_UPN=<user@tenant.onmicrosoft.com> -i sql\05_grant_report_reader.sql
*/

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = '$(READER_UPN)')
    CREATE USER [$(READER_UPN)] FROM EXTERNAL PROVIDER;

-- Read-only: the reporting tables and analysis views, nothing in staging.
GRANT SELECT ON SCHEMA::reporting TO [$(READER_UPN)];
GO
