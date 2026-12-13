output "inherit_assignment_ids" {
  description = "IDs of the inheritance assignments, for remediation tasks."
  value       = { for k, v in azurerm_management_group_policy_assignment.inherit : k => v.id }
}
