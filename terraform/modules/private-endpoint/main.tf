# A Private Endpoint with a DNS zone group, so Azure manages the A record in the
# central privatelink.* zone for you.
#
# Blog post: https://cloudwithdarius.de/blog/private-endpoints-dns-at-scale/
#
# Author: Darius James · https://cloudwithdarius.de

resource "azurerm_private_endpoint" "this" {
  name                          = var.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  subnet_id                     = var.subnet_id
  custom_network_interface_name = var.custom_network_interface_name
  tags                          = var.tags

  private_service_connection {
    name                           = var.subresource_name
    private_connection_resource_id = var.private_connection_resource_id
    subresource_names              = [var.subresource_name]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}
