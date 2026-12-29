output "aws_region" {
  description = "AWS deployment region"
  value       = var.aws_region
}

output "project_name" {
  description = "Project resource prefix"
  value       = var.project_name
}

output "vpc_id" {
  description = "JLIS VPC identifier"
  value       = aws_vpc.main.id
}

output "runner_instance_id" {
  description = "EC2 experiment runner identifier"
  value       = aws_instance.runner.id
}

output "primary_identifier" {
  description = "Primary database identifier"
  value       = aws_db_instance.primary.identifier
}

output "primary_endpoint" {
  description = "Primary database DNS hostname"
  value       = aws_db_instance.primary.address
}

output "database_port" {
  description = "PostgreSQL port"
  value       = aws_db_instance.primary.port
}

output "database_name" {
  description = "JLIS database name"
  value       = var.db_name
}

output "master_secret_arn" {
  description = "RDS managed master secret ARN"
  value       = aws_db_instance.primary.master_user_secret[0].secret_arn
}

output "app_secret_arn" {
  description = "Application secret ARN"
  value       = aws_secretsmanager_secret.app.arn
}

output "readonly_secret_arn" {
  description = "Readonly secret ARN"
  value       = aws_secretsmanager_secret.readonly.arn
}

output "replica_endpoint" {
  description = "Read replica DNS hostname when enabled"
  value       = try(aws_db_instance.replica[0].address, null)
}

output "proxy_endpoint" {
  description = "RDS Proxy DNS hostname when enabled"
  value       = try(aws_db_proxy.main[0].endpoint, null)
}

output "deployment_configuration" {
  description = "Current infrastructure configuration"
  value = {
    instance_class       = var.db_instance_class
    allocated_storage_gb = var.db_allocated_storage
    multi_az             = var.enable_multi_az
    read_replica         = var.enable_read_replica
    rds_proxy            = var.enable_rds_proxy
  }
}
