resource "aws_db_instance" "replica" {

  depends_on = [aws_cloudwatch_log_group.replica_postgresql]

  count = var.enable_read_replica ? 1 : 0

  identifier          = "${local.name_prefix}-replica"
  replicate_source_db = aws_db_instance.primary.identifier

  instance_class = var.replica_instance_class

  availability_zone = var.availability_zones[1]

  parameter_group_name = aws_db_parameter_group.main.name

  vpc_security_group_ids = [
    aws_security_group.rds.id
  ]

  publicly_accessible = false
  multi_az            = false

  storage_type          = "gp3"
  max_allocated_storage = 0

  auto_minor_version_upgrade = false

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

  tags = {
    Name = "${local.name_prefix}-replica"
    Role = "read-replica"
  }
}
