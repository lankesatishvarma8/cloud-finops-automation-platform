# Root Terraform Module - LendFlow Technologies FinOps & Cost Optimization Platform

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  # Global Tagging Governance - Enforces baseline tracking at API level!
  default_tags {
    tags = {
      business_unit    = var.mandatory_tags.business_unit
      environment      = var.environment
      owner            = var.mandatory_tags.owner
      team             = var.mandatory_tags.team
      cost_center      = var.mandatory_tags.cost_center
      application      = var.mandatory_tags.application
      compliance_scope = var.mandatory_tags.compliance_scope
      ttl              = var.mandatory_tags.ttl
    }
  }
}

# 1. Multi-AZ Cost-Optimized VPC Module
module "vpc" {
  source      = "./modules/vpc"
  environment = var.environment
  vpc_cidr    = var.vpc_cidr
  tags        = {} # Inherits provider-level default tags automatically
}

# 2. Centralized KMS & Compliance Security Module
module "security" {
  source      = "./modules/security"
  environment = var.environment
  tags        = {}
}

# 3. Graviton-based, Spot-optimized EKS Module
module "eks" {
  source              = "./modules/eks"
  environment         = var.environment
  vpc_id              = module.vpc.vpc_id
  private_app_subnets = module.vpc.private_app_subnets
  kms_key_arn         = module.security.kms_key_arn
  tags                = {}
}

# 4. Aurora PostgreSQL Multi-AZ & Serverless Database Module
module "rds" {
  source                    = "./modules/rds"
  environment               = var.environment
  vpc_id                    = module.vpc.vpc_id
  private_data_subnets      = module.vpc.private_data_subnets
  kms_key_arn               = module.security.kms_key_arn
  db_instance_class         = var.db_instance_class
  aurora_serverless_min_acu = var.aurora_serverless_min_acu
  aurora_serverless_max_acu = var.aurora_serverless_max_acu
  tags                      = {}
}

# 5. Document Management S3 Storage Lifecycle Module
module "s3" {
  source      = "./modules/s3"
  environment = var.environment
  kms_key_arn = module.security.kms_key_arn
  tags        = {}
}

# 6. Budget Governance & Anomaly Detection Module
module "cloudwatch" {
  source      = "./modules/cloudwatch"
  environment = var.environment
  tags        = {}
}

# 7. Lambda Serverless Scheduler & Cleanup Module
module "lambda" {
  source        = "./modules/lambda"
  environment   = var.environment
  aws_region    = var.aws_region
  sns_topic_arn = module.cloudwatch.sns_topic_arn
  tags          = {}
}
