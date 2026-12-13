variable "management_group_id" {
  description = "Resource ID of the management group, for example /providers/Microsoft.Management/managementGroups/landingzones."
  type        = string
}

variable "location" {
  description = "Region for the managed identities used by the Modify assignments."
  type        = string
  default     = "westeurope"
}

variable "required_tags" {
  description = "Tags every resource group must carry."
  type        = list(string)
  default     = ["Owner", "CostCenter", "Environment"]
}

variable "enforce" {
  description = "Start with false (DoNotEnforce), review compliance, then switch to true."
  type        = bool
  default     = false
}
