variable "location" {
  description = "Azure region"
  type        = string
  default     = "East Asia"
}

variable "resource_group_name" {
  type    = string
  default = "ccoe-mvp-rg"
}

variable "prefix" {
  type    = string
  default = "ccoe"
}

variable "k8s_node_count" {
  type    = number
  default = 1
}

variable "k8s_node_size" {
  type    = string
  default = "Standard_B4ms"
}

variable "db_admin_user" {
  type    = string
  default = "dbadmin"
}

variable "db_admin_password" {
  type        = string
  description = "Admin password for PostgreSQL Flexible Server"
  sensitive   = true
}

variable "budget_amount" {
  type    = number
  default = 50
}

variable "tags" {
  type = map(string)
  default = {
    env         = "dev"
    owner       = "webber"
    cost_center = "demo"
  }
}
