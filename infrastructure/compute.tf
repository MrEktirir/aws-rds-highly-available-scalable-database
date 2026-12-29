data "aws_ssm_parameter" "runner_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_instance" "runner" {
  ami           = data.aws_ssm_parameter.runner_ami.value
  instance_type = var.runner_instance_type

  subnet_id                   = aws_subnet.public.id
  associate_public_ip_address = true

  vpc_security_group_ids = [
    aws_security_group.runner.id
  ]

  iam_instance_profile = aws_iam_instance_profile.runner.name

  user_data                   = file("${path.module}/user_data.sh")
  user_data_replace_on_change = true

  monitoring = false

  credit_specification {
    cpu_credits = "standard"
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 10
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${local.name_prefix}-runner"
    Role = "experiment-runner"
  }

  depends_on = [
    aws_iam_role_policy_attachment.runner_ssm,
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.runner_https
  ]
}
