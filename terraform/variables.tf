# Global Variables for LendFlow FinOps and Cost Optimization Platform

variable "aws_region" {
  description = "The target AWS Region for data residency and localization regulations (RBI compliance)"
  type        = string
  default     = "ap-south-1" # Mumbai Region
}

variable "environment" {
  description = "Execution environment name"
  type        = string
  default     = "prod"
}

variable "company_name" {
  description = "Organization name"
  type        = string
  default     = "LendFlow Technologies"
}

variable "mandatory_tags" {
  description = "Unified governance tags required by AWS Organizations SCPs & Config rules"
  type = object({
    business_unit    = string
    environment      = string
    owner            = string
    team             = string
    cost_center      = string
    application      = string
    compliance_scope = string
    ttl              = string
  })
  default = {
    business_unit    = "retail-lending"
    environment      = "prod"
    owner            = "infrastructure-team@lendflow.tech"
    team             = "core-infra"
    cost_center      = "cc-lending-101"
    application      = "lendflow-core-banking"
    compliance_scope = "pci-dss-soc2-gdpr-rbi"
    ttl              = "infinite"
  }
}

variable "vpc_cidr" {
  description = "Subnet range for the main multi-AZ VPC network"
  type        = string
  default     = "10.0.0.0/16"
}

variable "enable_graviton" {
  description = "Toggle to enforce cost-effective ARM-based AWS Graviton instances"
  type        = bool
  default     = true
}

variable "db_instance_class" {
  description = "RDS DB instance class"
  type        = string
  default     = "db.r6g.xlarge" # Right-sized Graviton-based database instance for Prod
}

variable "aurora_serverless_min_acu" {
  description = "Minimum Aurora Serverless Capacity Units (ACUs) for dev/test databases"
  type        = number
  default     = 0.5
}

variable "aurora_serverless_max_acu" {
  description = "Maximum Aurora Serverless Capacity Units (ACUs) for dynamic scaling"
  type        = number
  default     = 4.0
}
