variable "subscription_id" {
  description = "Azure subscription to deploy into. Set it in terraform.tfvars (git-ignored), never in code."
  type        = string
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "centralus"
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "scanalytics"
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default = {
    project     = "azure-supply-chain-analytics"
    environment = "lab"
    owner       = "joshphillis"
    managed_by  = "terraform"
  }
}

variable "sql_entra_admin_login" {
  description = "Display name for the SQL server's Entra ID admin (your own sign-in). Usually your email address."
  type        = string
}

variable "client_ip" {
  description = "Your public IP address, so your machine can connect to Azure SQL. Leave null to skip the rule."
  type        = string
  default     = null
}

variable "deployer_object_id" {
  description = "Your Entra ID object ID (az ad signed-in-user show --query id -o tsv). Set it when Terraform signs in as a service principal; leave null if Terraform runs under your own az login."
  type        = string
  default     = null
}
