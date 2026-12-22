module "azure_infrastructure" {
  # Registry: source = "parseablehq/parseable/kubernetes//modules/azure-infrastructure"
  # Registry: version = "~> 0.1.0"
  source = "../../../modules/azure-infrastructure"

  name                            = var.name
  location                        = var.location
  kubernetes_version              = var.kubernetes_version
  network                         = var.network
  api_server_authorized_ip_ranges = var.api_server_authorized_ip_ranges
  node_groups                     = var.node_groups
  storage_account_name            = var.storage_account_name
  container_name                  = var.container_name
  tags                            = var.tags
}