resource "aws_security_group" "runner" {
  name        = "${local.name_prefix}-runner-sg"
  description = "JLIS experiment runner security group"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-runner-sg"
  }
}

resource "aws_security_group" "proxy" {
  name        = "${local.name_prefix}-proxy-sg"
  description = "JLIS RDS Proxy security group"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-proxy-sg"
  }
}

resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds-sg"
  description = "JLIS PostgreSQL security group"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${local.name_prefix}-rds-sg"
  }
}

resource "aws_vpc_security_group_egress_rule" "runner_https" {
  security_group_id = aws_security_group.runner.id
  description       = "HTTPS access to AWS services and repositories"

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

resource "aws_vpc_security_group_egress_rule" "runner_to_rds" {
  security_group_id            = aws_security_group.runner.id
  referenced_security_group_id = aws_security_group.rds.id
  description                  = "Direct PostgreSQL access"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

resource "aws_vpc_security_group_egress_rule" "runner_to_proxy" {
  security_group_id            = aws_security_group.runner.id
  referenced_security_group_id = aws_security_group.proxy.id
  description                  = "PostgreSQL access through RDS Proxy"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

resource "aws_vpc_security_group_ingress_rule" "proxy_from_runner" {
  security_group_id            = aws_security_group.proxy.id
  referenced_security_group_id = aws_security_group.runner.id
  description                  = "Accept PostgreSQL clients from runner"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

resource "aws_vpc_security_group_egress_rule" "proxy_to_rds" {
  security_group_id            = aws_security_group.proxy.id
  referenced_security_group_id = aws_security_group.rds.id
  description                  = "Forward PostgreSQL connections to RDS"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_runner" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = aws_security_group.runner.id
  description                  = "Direct PostgreSQL access from runner"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_proxy" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = aws_security_group.proxy.id
  description                  = "PostgreSQL access from RDS Proxy"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}
