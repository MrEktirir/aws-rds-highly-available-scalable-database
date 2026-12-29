resource "aws_cloudwatch_log_group" "primary_postgresql" {
  name = "/aws/rds/instance/${local.name_prefix}-primary/postgresql"

  retention_in_days = 1
}

resource "aws_cloudwatch_log_group" "replica_postgresql" {
  count = var.enable_read_replica ? 1 : 0

  name = "/aws/rds/instance/${local.name_prefix}-replica/postgresql"

  retention_in_days = 1
}

locals {
  primary_alarms = {
    high-cpu = {
      metric_name = "CPUUtilization"
      threshold   = 80
      comparison  = "GreaterThanOrEqualToThreshold"
      description = "Primary database CPU utilization >= 80 percent"
    }

    low-memory = {
      metric_name = "FreeableMemory"
      threshold   = 268435456
      comparison  = "LessThanOrEqualToThreshold"
      description = "Primary database freeable memory <= 256 MiB"
    }

    low-storage = {
      metric_name = "FreeStorageSpace"
      threshold   = 5368709120
      comparison  = "LessThanOrEqualToThreshold"
      description = "Primary database free storage <= 5 GiB"
    }

    high-read-latency = {
      metric_name = "ReadLatency"
      threshold   = 0.020
      comparison  = "GreaterThanOrEqualToThreshold"
      description = "Primary database average read latency >= 20 ms"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "primary" {
  for_each = local.primary_alarms

  alarm_name        = "${local.name_prefix}-${each.key}"
  alarm_description = each.value.description

  namespace   = "AWS/RDS"
  metric_name = each.value.metric_name

  comparison_operator = each.value.comparison
  threshold           = each.value.threshold

  statistic           = "Average"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 2

  treat_missing_data = "missing"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.primary.identifier
  }

  actions_enabled = false
}

resource "aws_cloudwatch_metric_alarm" "replica_lag" {
  count = var.enable_read_replica ? 1 : 0

  alarm_name        = "${local.name_prefix}-high-replica-lag"
  alarm_description = "Read replica lag >= 5 seconds"

  namespace   = "AWS/RDS"
  metric_name = "ReplicaLag"

  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 5

  statistic           = "Average"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 2

  treat_missing_data = "missing"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.replica[0].identifier
  }

  actions_enabled = false
}
