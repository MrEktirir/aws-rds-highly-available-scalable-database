resource "aws_secretsmanager_secret" "app" {
  name                    = "${local.name_prefix}/app"
  description             = "JLIS application database credentials"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret" "readonly" {
  name                    = "${local.name_prefix}/readonly"
  description             = "JLIS readonly database credentials"
  recovery_window_in_days = 0
}
