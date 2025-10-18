locals {
  name             = "${var.prefix}-mvp"
  aks_subnet_cidr  = "10.10.1.0/24"
  data_subnet_cidr = "10.10.2.0/24"
  vnet_cidr        = "10.10.0.0/16"
}

resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

# --- Networking (VNet, subnets, NAT GW) ---
resource "azurerm_virtual_network" "vnet" {
  name                = "${local.name}-vnet"
  address_space       = [local.vnet_cidr]
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "${local.name}-snet-aks"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [local.aks_subnet_cidr]
}

resource "azurerm_subnet" "data" {
  name                 = "${local.name}-snet-data"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [local.data_subnet_cidr]
}

resource "azurerm_public_ip" "natgw" {
  name                = "${local.name}-natgw-pip"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

# 保留原本的 NAT GW 與 Public IP 定義
resource "azurerm_nat_gateway" "ngw" {
  name                = "${local.name}-natgw"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  sku_name            = "Standard"
  tags                = var.tags
}

# 新增：將 Public IP 綁到 NAT GW
resource "azurerm_nat_gateway_public_ip_association" "ngw_pip" {
  nat_gateway_id       = azurerm_nat_gateway.ngw.id
  public_ip_address_id = azurerm_public_ip.natgw.id
}

# 既有：把 NAT GW 綁到 AKS 子網
resource "azurerm_subnet_nat_gateway_association" "aks" {
  subnet_id      = azurerm_subnet.aks.id
  nat_gateway_id = azurerm_nat_gateway.ngw.id
}

# --- Log Analytics ---
resource "azurerm_log_analytics_workspace" "law" {
  name                = "${local.name}-law"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# --- ACR ---
resource "random_string" "acr" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_container_registry" "acr" {
  name                = "${var.prefix}acr${random_string.acr.result}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = var.tags
}

# --- Storage Account + Blob (示範用) ---
resource "random_string" "st" {
  length  = 8
  upper   = false
  special = false
}

resource "azurerm_storage_account" "st" {
  name                          = "${var.prefix}st${random_string.st.result}"
  resource_group_name           = azurerm_resource_group.rg.name
  location                      = var.location
  account_tier                  = "Standard"
  account_replication_type      = "LRS"
  public_network_access_enabled = true
  tags                          = var.tags
}

resource "azurerm_storage_container" "data" {
  name                  = "appdata"
  storage_account_name  = azurerm_storage_account.st.name
  container_access_type = "private"
}

# --- PostgreSQL Flexible Server ---
resource "random_string" "db" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_postgresql_flexible_server" "pg" {
  name                   = "${local.name}-pg-${random_string.db.result}"
  resource_group_name    = azurerm_resource_group.rg.name
  location               = var.location
  version                = "16"
  administrator_login    = var.db_admin_user
  administrator_password = var.db_admin_password
  sku_name               = "B_Standard_B1ms"
  storage_mb             = 32768
  zone                   = "1"

  # MVP：先用公網 + 基礎防火牆。進階可改 VNET 整合。
  public_network_access_enabled = true

  tags = var.tags
}

# 允許所有 IP（MVP 快速通；請按需收斂）
resource "azurerm_postgresql_flexible_server_firewall_rule" "allow_all" {
  name             = "allowall"
  server_id        = azurerm_postgresql_flexible_server.pg.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}

resource "azurerm_postgresql_flexible_server_database" "appdb" {
  name      = "appdb"
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# --- AKS ---
resource "azurerm_kubernetes_cluster" "aks" {
  name                = "${local.name}-aks"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  dns_prefix          = "${local.name}-dns"

  default_node_pool {
    name                         = "system"
    vm_size                      = var.k8s_node_size
    node_count                   = var.k8s_node_count
    vnet_subnet_id               = azurerm_subnet.aks.id
    only_critical_addons_enabled = false
  }

  identity {
    type = "SystemAssigned"
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id
  }

  network_profile {
    network_plugin    = "azure"
    load_balancer_sku = "standard"
    outbound_type     = "loadBalancer" # NAT GW 仍可做 SNAT；保持預設更穩定
  }

  tags = var.tags
}

# AKS 拉 ACR 圖的權限
resource "azurerm_role_assignment" "aks_acrpull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
}

# --- FinOps：簡單預算（可延伸告警） ---
resource "azurerm_consumption_budget_resource_group" "budget" {
  name              = "${local.name}-budget"
  amount            = var.budget_amount
  time_grain        = "Monthly"
  resource_group_id = azurerm_resource_group.rg.id

  time_period {
    start_date = "2025-10-01T00:00:00Z"
    end_date   = "2025-12-31T23:59:59Z"
  }

  # ✅ 必填：至少一個 filter。這裡用你資源上已有的 tags.env=dev
  filter {
    tag {
      name     = "env"
      operator = "In"
      values   = [var.tags["env"]]
    }
  }

  # ✅ 至少一個通知
  notification {
    enabled        = true
    operator       = "GreaterThan"
    threshold      = 80
    contact_emails = ["you@example.com"] # 換成你的 email
  }

}
