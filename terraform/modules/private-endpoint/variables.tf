variable "name" {
  description = "Name of the Private Endpoint, for example pe-stdemo01-blob."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the Private Endpoint."
  type        = string
}

variable "location" {
  description = "Region of the Private Endpoint. Must match the subnet's region."
  type        = string
}

variable "subnet_id" {
  description = "Subnet the endpoint gets its private IP from."
  type        = string
}

variable "private_connection_resource_id" {
  description = "Resource ID of the target service, for example a storage account."
  type        = string
}

variable "subresource_name" {
  description = "Sub-resource (group ID), for example blob, dfs, vault or sqlServer."
  type        = string
}

variable "private_dns_zone_id" {
  description = "Resource ID of the matching privatelink.* zone in the connectivity subscription."
  type        = string
}

variable "custom_network_interface_name" {
  description = "Optional fixed name for the endpoint's network interface."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for the Private Endpoint."
  type        = map(string)
  default     = {}
}
