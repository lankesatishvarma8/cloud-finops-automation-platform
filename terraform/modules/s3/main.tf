# S3 Module - Secure Storage with Automated Glacier Lifecycle Transitions

variable "environment" { type = string }
variable "kms_key_arn" { type = string }
variable "tags" { type = map(string) }

# S3 Bucket for loan applications and document management
resource "aws_s3_bucket" "documents" {
  bucket        = "lendflow-${var.environment}-documents-storage-vault"
  force_destroy = var.environment == "prod" ? false : true

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-documents-vault"
  })
}

# Block all public access for PCI DSS & SOC 2 security compliance
resource "aws_s3_bucket_public_access_block" "block_public" {
  bucket = aws_s3_bucket.documents.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Enable versioning to protect against accidental deletion (SOC 2 requirement)
resource "aws_s3_bucket_versioning" "versioning" {
  bucket = aws_s3_bucket.documents.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Enforce Server-Side Encryption (SSE) using Master CMK
resource "aws_s3_bucket_server_side_encryption_configuration" "encrypt" {
  bucket = aws_s3_bucket.documents.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_arn
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

# Cost-Optimization Lifecycle Rules
resource "aws_s3_bucket_lifecycle_configuration" "lifecycle" {
  depends_on = [aws_s3_bucket_versioning.versioning]
  bucket     = aws_s3_bucket.documents.id

  rule {
    id     = "document-lifecycle-finops"
    status = "Enabled"

    filter {}

    # Transition active files to cost-effective storage tiers
    transition {
      days          = 30
      storage_class = "STANDARD_IA" # Save 40% vs standard
    }

    transition {
      days          = 90
      storage_class = "GLACIER" # Save 60% vs Standard-IA
    }

    transition {
      days          = 180
      storage_class = "DEEP_ARCHIVE" # Save 95% vs Standard - compliance archiving
    }

    # Clean up non-current versions to prevent bloat
    noncurrent_version_transition {
      noncurrent_days = 14
      storage_class   = "GLACIER"
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

# Outputs
output "bucket_id" { value = aws_s3_bucket.documents.id }
output "bucket_arn" { value = aws_s3_bucket.documents.arn }
output "bucket_domain_name" { value = aws_s3_bucket.documents.bucket_regional_domain_name }
