# RDS Module - Highly Available & Cost-Optimized Aurora PostgreSQL Serverless & Provisioned Clusters

variable "environment" { type = string }
variable "vpc_id" { type = string }
variable "private_data_subnets" { type = list(string) }
variable "kms_key_arn" { type = string }
variable "db_instance_class" { type = string }
variable "aurora_serverless_min_acu" { type = number }
variable "aurora_serverless_max_acu" { type = number }
variable "tags" { type = map(string) }

# RDS Subnet Group
resource "aws_db_subnet_group" "aurora" {
  name       = "lendflow-${var.environment}-aurora-subnet-group"
  subnet_ids = var.private_data_subnets

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-aurora-subnet-group"
  })
}

# RDS Security Group
resource "aws_security_group" "rds" {
  name        = "lendflow-${var.environment}-rds-sg"
  description = "Access to Aurora from EKS worker nodes"
  vpc_id      = var.vpc_id

  ingress {
    description = "PostgreSQL traffic from VPC app subnets"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["10.0.64.0/18"] # Allow EKS App private subnets
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-rds-sg"
  })
}

# Aurora Cluster Configuration
resource "aws_rds_cluster" "aurora" {
  cluster_identifier      = "lendflow-${var.environment}-db-cluster"
  engine                  = "aurora-postgresql"
  engine_version          = "15.3"
  database_name           = "lendflow_core"
  master_username         = "lendflow_admin"
  master_password         = "SecureLendFlowPass99!" # Use secret managers in real implementations
  backup_retention_period = 14
  preferred_backup_window = "02:00-03:00"
  db_subnet_group_name    = aws_db_subnet_group.aurora.name
  vpc_security_group_ids  = [aws_security_group.rds.id]
  storage_encrypted       = true
  kms_key_id              = var.kms_key_arn

  # Dev/Staging environments configure Serverless V2 scaling targets
  dynamic "serverlessv2_scaling_configuration" {
    for_each = var.environment != "prod" ? [1] : []
    content {
      min_capacity = var.aurora_serverless_min_acu
      max_capacity = var.aurora_serverless_max_acu
    }
  }

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-aurora-cluster"
  })
}

# Database Instance Provisioning
resource "aws_rds_cluster_instance" "instances" {
  count               = var.environment == "prod" ? 2 : 1 # Dev only needs 1 instance, Prod gets Multi-AZ (2 instances)
  identifier          = "lendflow-${var.environment}-db-instance-${count.index + 1}"
  cluster_identifier  = aws_rds_cluster.aurora.id
  engine              = aws_rds_cluster.aurora.engine
  engine_version      = aws_rds_cluster.aurora.engine_version
  publicly_accessible = false
  db_subnet_group_name = aws_db_subnet_group.aurora.name

  # Prod uses provisioned right-sized Graviton, Dev uses Serverless v2 instances
  instance_class = var.environment == "prod" ? var.db_instance_class : "db.serverless"

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-db-instance-${count.index + 1}"
  })
}

# Outputs
output "db_cluster_endpoint" { value = aws_rds_cluster.aurora.endpoint }
output "db_reader_endpoint" { value = aws_rds_cluster.aurora.reader_endpoint }
output "db_cluster_identifier" { value = aws_rds_cluster.aurora.cluster_identifier }
output "security_group_id" { value = aws_security_group.rds.id }
