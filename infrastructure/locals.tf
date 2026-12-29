locals {
  name_prefix = var.project_name

  common_tags = {
    Project     = var.project_name
    Environment = "learning"
    ManagedBy   = "Terraform"
    System      = "JLIS"
  }
}
