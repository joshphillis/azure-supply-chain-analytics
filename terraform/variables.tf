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
