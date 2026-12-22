resource "azurerm_resource_group" "parseable" {
  name     = "${var.name}-rg"
  location = var.location
  tags     = var.tags
}

resource "azurerm_virtual_network" "parseable" {
  name                = "${var.name}-vnet"
  address_space       = [var.network.vnet_cidr]
  location            = azurerm_resource_group.parseable.location
  resource_group_name = azurerm_resource_group.parseable.name
  tags                = var.tags
}

resource "azurerm_subnet" "nodes" {
  name                 = "nodes"
  resource_group_name  = azurerm_resource_group.parseable.name
  virtual_network_name = azurerm_virtual_network.parseable.name
  address_prefixes     = [var.network.subnet_cidr]
  service_endpoints    = ["Microsoft.Storage"]
}

resource "azurerm_user_assigned_identity" "aks" {
  name                = "${var.name}-identity"
  location            = azurerm_resource_group.parseable.location
  resource_group_name = azurerm_resource_group.parseable.name
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_network" {
  scope                = azurerm_subnet.nodes.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

# The query pool is AKS's required system pool; ingestor gets its own pool.
resource "azurerm_kubernetes_cluster" "parseable" {
  name                              = var.name
  location                          = azurerm_resource_group.parseable.location
  resource_group_name               = azurerm_resource_group.parseable.name
  dns_prefix                        = var.name
  kubernetes_version                = var.kubernetes_version
  sku_tier                          = "Free"
  local_account_disabled            = false
  role_based_access_control_enabled = true
  tags                              = var.tags

  default_node_pool {
    name            = "query"
    vm_size         = var.node_groups.query.vm_size
    node_count      = var.node_groups.query.count
    os_disk_size_gb = var.node_groups.query.disk_size
    vnet_subnet_id  = azurerm_subnet.nodes.id
    node_labels     = { role = "query" }
    type            = "VirtualMachineScaleSets"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  network_profile {
    network_plugin    = "azure"
    network_policy    = "azure"
    load_balancer_sku = "standard"
    outbound_type     = "loadBalancer"
  }

  api_server_access_profile {
    authorized_ip_ranges = var.api_server_authorized_ip_ranges
  }

  depends_on = [azurerm_role_assignment.aks_network]
}

resource "azurerm_kubernetes_cluster_node_pool" "ingestor" {
  name                  = "ingestor"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.parseable.id
  vm_size               = var.node_groups.ingestor.vm_size
  node_count            = var.node_groups.ingestor.count
  os_disk_size_gb       = var.node_groups.ingestor.disk_size
  vnet_subnet_id        = azurerm_subnet.nodes.id
  node_labels           = { role = "ingestor" }
  mode                  = "User"
  tags                  = var.tags
}

resource "azurerm_storage_account" "parseable" {
  name                            = var.storage_account_name
  resource_group_name             = azurerm_resource_group.parseable.name
  location                        = azurerm_resource_group.parseable.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = var.tags

  network_rules {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    virtual_network_subnet_ids = [azurerm_subnet.nodes.id]
    ip_rules = flatten([
      for cidr in var.api_server_authorized_ip_ranges :
      endswith(cidr, "/31") ? [cidrhost(cidr, 0), cidrhost(cidr, 1)] :
      [endswith(cidr, "/32") ? cidrhost(cidr, 0) : cidr]
    ])
  }
}

resource "azurerm_storage_container" "parseable" {
  name                  = var.container_name
  storage_account_id    = azurerm_storage_account.parseable.id
  container_access_type = "private"
}
