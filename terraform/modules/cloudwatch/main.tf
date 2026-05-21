# CloudWatch & Cost Governance Module - Budgets & Anomaly Detection

variable "environment" { type = string }
variable "tags" { type = map(string) }

# SNS Topic for Cost Alerts & Anomaly Notifications
resource "aws_sns_topic" "cost_alerts" {
  name = "lendflow-${var.environment}-cost-alerts"

  tags = var.tags
}

resource "aws_sns_topic_policy" "default" {
  arn    = aws_sns_topic.cost_alerts.arn
  policy = data.aws_iam_policy_document.sns_topic_policy.json
}

data "aws_iam_policy_document" "sns_topic_policy" {
  statement {
    actions = ["SNS:Publish"]
    effect  = "Allow"
    principals {
      type        = "Service"
      identifiers = ["budgets.amazonaws.com", "costalerts.amazonaws.com"]
    }
    resources = [aws_sns_topic.cost_alerts.arn]
  }
}

# AWS Budget - Enforcing the $78,000/month Optimized Spend Target
resource "aws_budgets_budget" "monthly_budget" {
  name              = "lendflow-${var.environment}-monthly-budget"
  budget_type       = "COST"
  limit_amount      = "78000" # Our Target Monthly Budget after 56.7% Savings
  limit_unit        = "USD"
  time_period_start = "2026-05-01_00:00"
  time_period_end   = "2080-01-01_00:00"
  time_unit         = "MONTHLY"

  # Alert at 50% of monthly budget (Forecasted or Actual)
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 50
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
    subscriber_email_addresses = ["finops-alerts@lendflow.tech"]
  }

  # Alert at 80% of monthly budget (Forecasted or Actual)
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
    subscriber_email_addresses = ["finops-alerts@lendflow.tech"]
  }

  # Alert at 100% of monthly budget (Actual)
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
    subscriber_email_addresses = ["finops-alerts@lendflow.tech"]
  }

  tags = var.tags
}

# AWS Cost Explorer Anomaly Monitor - Auto-detects cost spikes
resource "aws_ce_anomaly_monitor" "service_monitor" {
  name              = "lendflow-${var.environment}-cost-anomaly-monitor"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"

  tags = var.tags
}

# AWS Cost Explorer Anomaly Subscription - Integrated with SNS Alerting
resource "aws_ce_anomaly_subscription" "daily_subscription" {
  name             = "lendflow-${var.environment}-daily-anomaly-subscription"
  frequency        = "DAILY"
  monitor_arn_list = [aws_ce_anomaly_monitor.service_monitor.arn]

  subscriber {
    address = aws_sns_topic.cost_alerts.arn
    type    = "SNS"
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      values        = ["500"]
      match_options = ["GREATER_THAN_OR_EQUAL"]
    }
  }

  tags = var.tags
}

# Outputs
output "sns_topic_arn" { value = aws_sns_topic.cost_alerts.arn }
