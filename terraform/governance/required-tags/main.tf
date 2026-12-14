# Required tags: deny resource groups without them, inherit them onto resources.
#
# Blog post: https://cloudwithdarius.de/blog/tagging-that-survives-real-teams/
#
# Author: Darius James · https://cloudwithdarius.de

locals {
  require_tag_on_rg   = "/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025"
  inherit_tag_from_rg = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070"
  tags                = toset(var.required_tags)
}

resource "azurerm_management_group_policy_assignment" "require" {
  for_each = local.tags

  name                 = substr("req-rg-${lower(each.value)}", 0, 24)
  display_name         = "Require ${each.value} tag on resource groups"
  management_group_id  = var.management_group_id
  policy_definition_id = local.require_tag_on_rg
  enforce              = var.enforce

  parameters = jsonencode({
    tagName = { value = each.value }
  })

  non_compliance_message {
    content = "Resource groups must have a ${each.value} tag. Add it to the resource group and deploy again."
  }
}

resource "azurerm_management_group_policy_assignment" "inherit" {
  for_each = local.tags

  name                 = substr("inh-${lower(each.value)}", 0, 24)
  display_name         = "Inherit ${each.value} tag from the resource group"
  management_group_id  = var.management_group_id
  policy_definition_id = local.inherit_tag_from_rg
  location             = var.location

  identity {
    type = "SystemAssigned"
  }

  parameters = jsonencode({
    tagName = { value = each.value }
  })
}

resource "azurerm_role_assignment" "tag_contributor" {
  for_each = local.tags

  scope                = var.management_group_id
  role_definition_name = "Tag Contributor"
  principal_id         = azurerm_management_group_policy_assignment.inherit[each.key].identity[0].principal_id
  principal_type       = "ServicePrincipal"
}
