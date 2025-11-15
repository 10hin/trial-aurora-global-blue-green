locals {
  project_name = "trial-aurora-global-blue-green"

  instance_class = "db.r6g.large"
}

data "aws_availability_zones" "east" {
  provider = aws.japaneast
  state    = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

data "aws_availability_zones" "west" {
  provider = aws.japanwest
  state    = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

resource "random_password" "master_password" {
  length           = 41
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

data "aws_rds_engine_version" "this" {
  engine       = "aurora-mysql"
  default_only = true
  latest       = true
}

resource "aws_rds_global_cluster" "this" {
  global_cluster_identifier = local.project_name
  engine                    = data.aws_rds_engine_version.this.engine
  engine_version            = data.aws_rds_engine_version.this.version_actual
}

module "network_east" {
  providers = {
    aws = aws.japaneast
  }
  source = "github.com/10hin/terraform-modules//aws/simple-vpc"

  base_name              = "${local.project_name}-east"
  cidr_block             = "10.0.0.0/16"
  nat_gateway_allocation = "single"
}

resource "aws_secretsmanager_secret" "east_master_password" {
  provider = aws.japaneast
  name     = "${local.project_name}-east-masterpassword"
}
resource "aws_secretsmanager_secret_version" "east_master_password" {
  provider                 = aws.japaneast
  secret_id                = aws_secretsmanager_secret.east_master_password.arn
  secret_string_wo         = random_password.master_password.result
  secret_string_wo_version = 0
}

resource "aws_db_subnet_group" "east" {
  provider   = aws.japaneast
  name       = "${local.project_name}-east"
  subnet_ids = module.network_east.private_subnet_ids
}

resource "aws_rds_cluster_parameter_group" "east" {
  provider = aws.japaneast
  name     = "${local.project_name}-east-cluster"
  family   = data.aws_rds_engine_version.this.parameter_group_family
}

resource "aws_db_parameter_group" "east" {
  provider = aws.japaneast
  name     = "${local.project_name}-east-instance"
  family   = data.aws_rds_engine_version.this.parameter_group_family
}

resource "aws_security_group" "aurora_east" {
  provider = aws.japaneast
  name     = "${local.project_name}-aurora-east"
  vpc_id   = module.network_east.vpc_id
}

resource "aws_rds_cluster" "east" {
  provider                         = aws.japaneast
  cluster_identifier               = "${local.project_name}-east"
  engine                           = aws_rds_global_cluster.this.engine
  engine_version                   = aws_rds_global_cluster.this.engine_version_actual
  availability_zones               = data.aws_availability_zones.east.names
  database_name                    = "bluegreen"
  master_username                  = "admin"
  master_password_wo               = random_password.master_password.result
  master_password_wo_version       = 0
  global_cluster_identifier        = aws_rds_global_cluster.this.global_cluster_identifier
  db_subnet_group_name             = aws_db_subnet_group.east.name
  db_cluster_parameter_group_name  = aws_rds_cluster_parameter_group.east.name
  db_instance_parameter_group_name = aws_db_parameter_group.east.name
  vpc_security_group_ids = [
    aws_security_group.aurora_east.id,
  ]
  skip_final_snapshot = true
}

resource "aws_rds_cluster_instance" "east_main" {
  provider             = aws.japaneast
  for_each             = zipmap(data.aws_availability_zones.east.zone_ids, data.aws_availability_zones.east.names)
  engine               = data.aws_rds_engine_version.this.engine
  engine_version       = data.aws_rds_engine_version.this.version_actual
  cluster_identifier   = aws_rds_cluster.east.cluster_identifier
  identifier           = "${aws_rds_cluster.east.cluster_identifier}-main-${each.key}"
  instance_class       = local.instance_class
  db_subnet_group_name = aws_db_subnet_group.east.name
}



module "network_west" {
  providers = {
    aws = aws.japanwest
  }
  source = "github.com/10hin/terraform-modules//aws/simple-vpc"

  base_name              = "${local.project_name}-west"
  cidr_block             = "10.128.0.0/16"
  nat_gateway_allocation = "single"
}

resource "aws_secretsmanager_secret" "west_master_password" {
  provider = aws.japanwest
  name     = "${local.project_name}-west-masterpassword"
}
resource "aws_secretsmanager_secret_version" "west_master_password" {
  provider                 = aws.japanwest
  secret_id                = aws_secretsmanager_secret.west_master_password.arn
  secret_string_wo         = random_password.master_password.result
  secret_string_wo_version = 0
}

resource "aws_db_subnet_group" "west" {
  provider   = aws.japanwest
  name       = "${local.project_name}-west"
  subnet_ids = module.network_west.private_subnet_ids
}

resource "aws_rds_cluster_parameter_group" "west" {
  provider = aws.japanwest
  name     = "${local.project_name}-west-cluster"
  family   = data.aws_rds_engine_version.this.parameter_group_family
}

resource "aws_db_parameter_group" "west" {
  provider = aws.japanwest
  name     = "${local.project_name}-west-instance"
  family   = data.aws_rds_engine_version.this.parameter_group_family
}

resource "aws_security_group" "aurora_west" {
  provider = aws.japanwest
  name     = "${local.project_name}-aurora-west"
  vpc_id   = module.network_west.vpc_id
}

resource "aws_rds_cluster" "west" {
  provider                         = aws.japanwest
  cluster_identifier               = "${local.project_name}-west"
  engine                           = aws_rds_global_cluster.this.engine
  engine_version                   = aws_rds_global_cluster.this.engine_version_actual
  availability_zones               = data.aws_availability_zones.west.names
  global_cluster_identifier        = aws_rds_global_cluster.this.global_cluster_identifier
  db_subnet_group_name             = aws_db_subnet_group.west.name
  db_cluster_parameter_group_name  = aws_rds_cluster_parameter_group.west.name
  db_instance_parameter_group_name = aws_db_parameter_group.west.name
  vpc_security_group_ids = [
    aws_security_group.aurora_west.id,
  ]
  skip_final_snapshot = true
  lifecycle {
    ignore_changes = [
      replication_source_identifier,
    ]
  }
  depends_on = [
    aws_rds_cluster_instance.east_main,
  ]
}

resource "aws_rds_cluster_instance" "west_main" {
  provider             = aws.japanwest
  for_each             = zipmap(data.aws_availability_zones.west.zone_ids, data.aws_availability_zones.west.names)
  engine               = data.aws_rds_engine_version.this.engine
  engine_version       = data.aws_rds_engine_version.this.version_actual
  cluster_identifier   = aws_rds_cluster.west.cluster_identifier
  identifier           = "${aws_rds_cluster.west.cluster_identifier}-main-${each.key}"
  instance_class       = local.instance_class
  db_subnet_group_name = aws_db_subnet_group.west.name
}
