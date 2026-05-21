# Security Module - Encryption (KMS) & General IAM Structures for Compliance

variable "environment" { type = string }
variable "tags" { type = map(string) }

# KMS Customer Managed Key (CMK) for encryption-at-rest across all services
resource "aws_kms_key" "master" {
  description             = "LendFlow master encryption key for PCI DSS and SOC 2 data protection"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-kms-master"
  })
}

resource "aws_kms_alias" "master_alias" {
  name          = "alias/lendflow-${var.environment}-master-key"
  target_key_id = aws_kms_key.master.key_id
}

# IAM Policies for Cluster Roles & CloudWatch Audits
resource "aws_iam_role" "cloudwatch_flow_logs" {
  name = "lendflow-${var.environment}-vpc-flow-logs-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "vpc-flow-logs.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "flow_logs_policy" {
  name = "lendflow-${var.environment}-vpc-flow-logs-policy"
  role = aws_iam_role.cloudwatch_flow_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}

# Outputs
output "kms_key_arn" { value = aws_kms_key.master.arn }
output "kms_key_id" { value = aws_kms_key.master.key_id }
output "flow_logs_role_arn" { value = aws_iam_role.cloudwatch_flow_logs.arn }
