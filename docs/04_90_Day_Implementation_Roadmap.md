# LendFlow Technologies - 90-Day FinOps Implementation Roadmap

This chronological roadmap outlines the execution phases required to transition **LendFlow Technologies** from an unoptimized cloud baseline to an agile, cost-efficient, and continuously governed FinOps operating structure.

```
Days 1-30: INFORM           Days 31-60: OPTIMIZE         Days 61-90: OPERATE
┌────────────────────────┐   ┌────────────────────────┐   ┌────────────────────────┐
│ - Enforce Tag Policy   │   │ - Idle resource stop   │   │ - Jenkins Cost Gates   │
│ - Deploy Budgets & SNS │ ═>│ - Migrate to Graviton  │ ═>│ - Config Rule Audits   │
│ - Cost Dashboards      │   │ - S3 Lifecycle shifts  │   │ - Weekly/Monthly Syncs │
│ - Anomaly Detection    │   │ - EKS Spot Node Groups │   │ - Unit Metric Review   │
└────────────────────────┘   └────────────────────────┘   └────────────────────────┘
```

---

## Phase 1: Days 1-30 - The INFORM Phase (Cost Visibility & Governance Setup)

The primary goal of the first 30 days is to achieve **100% cost allocation transparency** across all environments and establish cost alerts.

### 📅 Week 1-2: Tagging Governance & SCP Restrictions
- Deploy the **Unified Tagging Policy** defining the 8 mandatory allocation keys (`business_unit`, `environment`, etc.).
- Apply the AWS Organizations **Service Control Policy (SCP)** to block provisioning of untagged EC2 and RDS instances in staging and production accounts.
- Distribute tagging compliance guidelines to all microservice engineering leads.

### 📅 Week 3-4: Budgets, Anomalies & Grafana Dashboards
- Deploy **AWS Budgets** in the Billing console, establishing the monthly limit of $78,000 with tiered notifications (50%, 80%, 100%).
- Configure **AWS Cost Anomaly Detection** and integrate the alert system with Slack using the `cost_anomaly_notifier.py` Lambda script.
- Provision Prometheus cost exporters and import the **LendFlow Cost Control Center** Grafana Dashboard.

---

## Phase 2: Days 31-60 - The OPTIMIZE Phase (Immediate Savings Execution)

The second 30 days focus on executing structural changes to achieve our **$102,000/month cost reduction** target.

### 📅 Week 5-6: Non-Production Scheduled Shutdowns & Right-sizing
- Deploy the `environment_scheduler.py` Lambda script to shut down non-production EC2 and RDS instances from 19:00 to 07:00 IST (Mon-Fri) and weekends.
- Migrate development and testing databases to **Aurora Serverless v2**, allowing clusters to automatically scale down to 0.5 ACUs when idle.
- Analyze CPU and memory profiles in EKS and apply right-sized container configurations.

### 📅 Week 7-8: Spot Instances & Storage Transitions
- Build and activate the Graviton ARM-based **Spot Node Group** (`m6g.large`/`c6g.large`) for the 12 stateless microservices in the EKS cluster, securing immediate 72% compute discounts.
- Configure S3 Documents Bucket **Lifecycle Policies**, transitioning static attachment PDFs to S3 Standard-IA at day 30, and archiving to Glacier Deep Archive at day 180.
- Execute the `ebs_snapshot_cleaner.py` daily sweep script to delete unattached EBS disks and orphaned snapshots.

---

## Phase 3: Days 61-90 - The OPERATE Phase (Continuous Automation & Culture)

The final 30 days build permanent automation gates and operational habits to prevent cloud cost drift.

### 📅 Week 9-10: Jenkins Cost Gates & Policy-as-Code
- Integrate **Jenkins CI/CD Pipeline** with automated cost control stages.
- Force pre-deployment gates utilizing `policy_check.sh` and `cost_analysis.py`, blocking any commit that increases monthly spend by >$1,000 without authorized FinOps override tokens.
- Deploy AWS Config rules to monitor and alert on unencrypted volumes, untagged resources, or open security groups.

### 📅 Week 11-12: Operational Review Cadences & Unit Metrics
- Formally launch the **Weekly Cost Triage meeting** (30 mins) with DevOps and EKS platform engineers.
- Establish the **Monthly Executive Business Review** (1 hour) with the CFO and VP of Engineering, evaluating actual spend against the $78,000 budget and tracking the **Cost-per-Loan-Application** unit metric.
- Transition long-term compute baselines to 1-Year Compute Savings Plans to secure stable, locked-in discounts.
