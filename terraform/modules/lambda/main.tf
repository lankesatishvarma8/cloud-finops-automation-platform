# Lambda Module - Provisioning and Orchestrating Serverless FinOps Cost Automation Scripts

variable "environment" { type = string }
variable "aws_region" { type = string }
variable "sns_topic_arn" { type = string }
variable "tags" { type = map(string) }

# Data sources to package local Python files
data "archive_file" "scheduler" {
  type        = "zip"
  source_file = "${path.module}/../../../lambda/environment_scheduler.py"
  output_path = "${path.module}/files/environment_scheduler.zip"
}

data "archive_file" "ebs_cleaner" {
  type        = "zip"
  source_file = "${path.module}/../../../lambda/ebs_snapshot_cleaner.py"
  output_path = "${path.module}/files/ebs_snapshot_cleaner.zip"
}

data "archive_file" "tag_enforcer" {
  type        = "zip"
  source_file = "${path.module}/../../../lambda/tag_enforcer.py"
  output_path = "${path.module}/files/tag_enforcer.zip"
}

data "archive_file" "anomaly_notifier" {
  type        = "zip"
  source_file = "${path.module}/../../../lambda/cost_anomaly_notifier.py"
  output_path = "${path.module}/files/cost_anomaly_notifier.zip"
}

# Unified IAM execution role for FinOps Lambda scripts
resource "aws_iam_role" "lambda_exec" {
  name = "lendflow-${var.environment}-lambda-finops-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Custom policy for resource cleanups, stopping, and logging
resource "aws_iam_policy" "lambda_policy" {
  name        = "lendflow-${var.environment}-lambda-finops-policy"
  description = "Allows EKS, EC2, EBS, RDS, S3, and CloudWatch audits for cost optimization"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:StopInstances",
          "ec2:StartInstances",
          "ec2:DescribeVolumes",
          "ec2:DeleteVolume",
          "ec2:DescribeSnapshots",
          "ec2:DeleteSnapshot",
          "ec2:CreateTags",
          "ec2:DescribeImages"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "rds:DescribeDBClusters",
          "rds:StopDBCluster",
          "rds:StartDBCluster",
          "rds:ListTagsForResource",
          "rds:AddTagsToResource"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ListAllMyBuckets",
          "s3:GetBucketTagging",
          "s3:PutBucketTagging"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = aws_iam_policy.lambda_policy.arn
}

# 1. Environment Shutdown/Startup Scheduler Lambda
resource "aws_lambda_function" "scheduler" {
  filename         = data.archive_file.scheduler.output_path
  function_name    = "lendflow-${var.environment}-env-scheduler"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "environment_scheduler.lambda_handler"
  source_code_hash = data.archive_file.scheduler.output_base64sha256
  runtime          = "python3.10"
  timeout          = 300

  environment {
    variables = {
      ENVIRONMENT = var.environment
    }
  }

  tags = var.tags
}

# 2. EBS Snapshot Cleaner Lambda
resource "aws_lambda_function" "ebs_cleaner" {
  filename         = data.archive_file.ebs_cleaner.output_path
  function_name    = "lendflow-${var.environment}-ebs-cleaner"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "ebs_snapshot_cleaner.lambda_handler"
  source_code_hash = data.archive_file.ebs_cleaner.output_base64sha256
  runtime          = "python3.10"
  timeout          = 300

  tags = var.tags
}

# 3. Tag Enforcer Lambda
resource "aws_lambda_function" "tag_enforcer" {
  filename         = data.archive_file.tag_enforcer.output_path
  function_name    = "lendflow-${var.environment}-tag-enforcer"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "tag_enforcer.lambda_handler"
  source_code_hash = data.archive_file.tag_enforcer.output_base64sha256
  runtime          = "python3.10"
  timeout          = 300

  tags = var.tags
}

# 4. Cost Anomaly Notifier Lambda
resource "aws_lambda_function" "anomaly_notifier" {
  filename         = data.archive_file.anomaly_notifier.output_path
  function_name    = "lendflow-${var.environment}-anomaly-notifier"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "cost_anomaly_notifier.lambda_handler"
  source_code_hash = data.archive_file.anomaly_notifier.output_base64sha256
  runtime          = "python3.10"
  timeout          = 60

  environment {
    variables = {
      SLACK_WEBHOOK_URL = "YOUR_SLACK_WEBHOOK_URL"
      AWS_REGION        = var.aws_region
    }
  }

  tags = var.tags
}

# ----------------- EVENTBRIDGE SCHEDULING -----------------

# Cron Trigger 1: Environment Stop (19:00 IST = 13:30 UTC, Mon-Fri)
resource "aws_cloudwatch_event_rule" "stop_schedule" {
  name                = "lendflow-${var.environment}-cron-stop-rule"
  description         = "Trigger off-hours shutdown at 19:00 IST (13:30 UTC) Monday-Friday"
  schedule_expression = "cron(30 13 ? * MON-FRI *)"

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "stop_target" {
  rule      = aws_cloudwatch_event_rule.stop_schedule.name
  target_id = "StopEnv"
  arn       = aws_lambda_function.scheduler.arn
  input     = jsonencode({ action = "stop", environment = var.environment })
}

resource "aws_lambda_permission" "allow_eventbridge_stop" {
  statement_id  = "AllowExecutionFromEventBridgeStop"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scheduler.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.stop_schedule.arn
}

# Cron Trigger 2: Environment Start (07:00 IST = 01:30 UTC, Mon-Fri)
resource "aws_cloudwatch_event_rule" "start_schedule" {
  name                = "lendflow-${var.environment}-cron-start-rule"
  description         = "Trigger business-hours startup at 07:00 IST (01:30 UTC) Monday-Friday"
  schedule_expression = "cron(30 1 ? * MON-FRI *)"

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "start_target" {
  rule      = aws_cloudwatch_event_rule.start_schedule.name
  target_id = "StartEnv"
  arn       = aws_lambda_function.scheduler.arn
  input     = jsonencode({ action = "start", environment = var.environment })
}

resource "aws_lambda_permission" "allow_eventbridge_start" {
  statement_id  = "AllowExecutionFromEventBridgeStart"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scheduler.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.start_schedule.arn
}

# Cron Trigger 3: Storage EBS Cleaner (Daily at 00:00 UTC)
resource "aws_cloudwatch_event_rule" "cleanup_schedule" {
  name                = "lendflow-${var.environment}-ebs-cleanup-rule"
  description         = "Trigger EBS and Snapshot cleanup daily at 00:00 UTC"
  schedule_expression = "cron(0 0 * * ? *)"

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "cleanup_target" {
  rule      = aws_cloudwatch_event_rule.cleanup_schedule.name
  target_id = "CleanEBS"
  arn       = aws_lambda_function.ebs_cleaner.arn
}

resource "aws_lambda_permission" "allow_eventbridge_cleanup" {
  statement_id  = "AllowExecutionFromEventBridgeCleanup"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ebs_cleaner.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.cleanup_schedule.arn
}

# SNS Alerting Association for Cost Anomalies (Directly Invokes Anomaly Notifier)
resource "aws_sns_topic_subscription" "anomaly_subscription" {
  topic_arn = var.sns_topic_arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.anomaly_notifier.arn
}

resource "aws_lambda_permission" "allow_sns" {
  statement_id  = "AllowExecutionFromSNS"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.anomaly_notifier.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = var.sns_topic_arn
}
