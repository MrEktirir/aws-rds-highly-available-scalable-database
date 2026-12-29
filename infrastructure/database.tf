resource "aws_db_parameter_group" "main" {
  name        = "${local.name_prefix}-postgres16"
  family      = "postgres16"
  description = "JLIS PostgreSQL performance and security parameters"

  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "immediate"
  }

  parameter {
    name         = "shared_preload_libraries"
    value        = "pg_stat_statements,pg_tle"
    apply_method = "pending-reboot"
  }

  parameter {
    name         = "pg_stat_statements.track"
    value        = "all"
    apply_method = "immediate"
  }

  parameter {
    name         = "log_min_duration_statement"
    value        = "500"
    apply_method = "immediate"
  }

  parameter {
    name         = "log_lock_waits"
    value        = "1"
    apply_method = "immediate"
  }
}

resource "aws_db_instance" "primary" {

  depends_on = [aws_cloudwatch_log_group.primary_postgresql]

  identifier = "${local.name_prefix}-primary"

  engine               = "postgres"
  engine_version       = var.db_engine_version
  instance_class       = var.db_instance_class
  parameter_group_name = aws_db_parameter_group.main.name

  db_name  = var.db_name
  username = var.db_master_username
  port     = 5432

  manage_master_user_password         = true
  iam_database_authentication_enabled = false

  allocated_storage     = var.db_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true
  max_allocated_storage = 0

  db_subnet_group_name = aws_db_subnet_group.main.name

  vpc_security_group_ids = [
    aws_security_group.rds.id
  ]

  publicly_accessible = false
  multi_az            = var.enable_multi_az

  backup_retention_period = 1

  auto_minor_version_upgrade  = false
  allow_major_version_upgrade = false

  apply_immediately = true

  performance_insights_enabled          = true
  performance_insights_retention_period = 7
  database_insights_mode                = "standard"

  monitoring_interval = 0

  enabled_cloudwatch_logs_exports = [
    "postgresql"
  ]

  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true
  copy_tags_to_snapshot    = true

  tags = {
    Name = "${local.name_prefix}-primary"
    Role = "primary-database"
  }
}
