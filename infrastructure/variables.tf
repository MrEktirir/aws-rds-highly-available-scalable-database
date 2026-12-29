variable "aws_region" {
  type    = string
  default = "eu-central-1"
}

variable "aws_profile" {
  type    = string
  default = "rds-ha-scalable"
}

variable "project_name" {
  type    = string
  default = "rds-ha-scalable"
}

variable "availability_zones" {
  type    = list(string)
  default = ["eu-central-1a", "eu-central-1b"]
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "private_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.2.0/24", "10.0.3.0/24"]
}

variable "runner_instance_type" {
  type    = string
  default = "t4g.small"
}

variable "db_instance_class" {
  type    = string
  default = "db.t4g.small"
}

variable "replica_instance_class" {
  type    = string
  default = "db.t4g.small"
}

variable "db_engine_version" {
  type    = string
  default = "16.16"
}

variable "db_allocated_storage" {
  type    = number
  default = 20
}

variable "db_name" {
  type    = string
  default = "jlis"
}

variable "db_master_username" {
  type    = string
  default = "dbadmin"
}

variable "enable_multi_az" {
  type    = bool
  default = false
}

variable "enable_read_replica" {
  type    = bool
  default = false
}

variable "enable_rds_proxy" {
  type    = bool
  default = false
}
