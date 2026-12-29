resource "aws_db_proxy" "main" {
  count = var.enable_rds_proxy ? 1 : 0

  name          = "${local.name_prefix}-proxy"
  engine_family = "POSTGRESQL"

  role_arn = aws_iam_role.proxy[0].arn

  require_tls         = true
  idle_client_timeout = 300
  debug_logging       = false

  vpc_subnet_ids = aws_subnet.private[*].id

  vpc_security_group_ids = [
    aws_security_group.proxy.id
  ]

  auth {
    auth_scheme               = "SECRETS"
    iam_auth                  = "DISABLED"
    secret_arn                = aws_secretsmanager_secret.app.arn
    client_password_auth_type = "POSTGRES_SCRAM_SHA_256"
  }

  depends_on = [
    aws_iam_role_policy.proxy_access
  ]

  tags = {
    Name = "${local.name_prefix}-proxy"
    Role = "connection-proxy"
  }
}

resource "aws_db_proxy_default_target_group" "main" {
  count = var.enable_rds_proxy ? 1 : 0

  db_proxy_name = aws_db_proxy.main[0].name

  connection_pool_config {
    connection_borrow_timeout    = 10
    max_connections_percent      = 70
    max_idle_connections_percent = 35
  }
}

resource "aws_db_proxy_target" "primary" {
  count = var.enable_rds_proxy ? 1 : 0

  db_proxy_name = aws_db_proxy.main[0].name

  target_group_name = aws_db_proxy_default_target_group.main[0].name

  db_instance_identifier = aws_db_instance.primary.identifier
}
