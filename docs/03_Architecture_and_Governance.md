# LendFlow Technologies - Cloud FinOps & Cost Optimization Platform

## 1. Architecture Overview

The following diagram illustrates LendFlow's optimized AWS cloud-native architecture:

```mermaid
graph TD
    subgraph AWS Cloud [AWS Cloud - ap-south-1 Mumbai Region]
        subgraph Edge [Edge & Delivery Layer]
            R53[Amazon Route 53]
            CF[Amazon CloudFront CDN]
            WAF[AWS WAF Security]
        end

        subgraph VPC [AWS VPC - Network Layer 10.0.0.0/16]
            ALB[Application Load Balancer]
            
            subgraph Public Subnets [Public Subnet - Load Balancing & NAT]
                NAT[NAT Gateways - Minimized]
            end
            
            subgraph Private App Subnets [Private Subnets - EKS App Layer]
                EKS[Amazon EKS Cluster]
                ASG[EC2 Auto Scaling Groups / Karpenter]
                Pods[12 Microservices + HPA]
            end
            
            subgraph Private Data Subnets [Private Subnets - Database Layer]
                RDS[Amazon RDS/Aurora Auto-Scaling]
            end
            
            subgraph Endpoints [VPC Cost-Optimization Endpoints]
                VPCE_S3[S3 Gateway Endpoint - Free]
                VPCE_ECR[ECR Interface Endpoints - Internal]
            end
        end
        
        subgraph Storage [Optimized Storage]
            S3[Amazon S3 + Glacier Lifecycle]
        end

        subgraph FinOps [FinOps & Governance Layer]
            CW[CloudWatch + Anomaly Detection]
            Budgets[AWS Budgets & Alerts]
            Config[AWS Config Rules]
            Prometheus[Prometheus Exporter]
            Grafana[Grafana Cost Dashboards]
            Lambdas[FinOps Lambda Automation]
        end
    end

    User-->R53
    R53-->CF
    CF-->WAF
    WAF-->ALB
    ALB-->EKS
    EKS-->RDS
    EKS-->S3
    Pods-->Prometheus
    Prometheus-->Grafana
    CW-->Lambdas
    Budgets-->Lambdas
```

---

## 2. Mandatory Tagging Governance Policy

LendFlow implements an automated "no tag, no boot" policy. The following 8 mandatory tags must be present on every infrastructure asset:

| Tag Key | Expected Values | Description / Allocation Purpose |
| :--- | :--- | :--- |
| `business_unit` | `retail-lending`, `commercial-lending` | Tracks expenditure against core business verticals. |
| `environment` | `dev`, `staging`, `prod` | Distinguishes non-prod resources for scheduled shutdowns. |
| `owner` | Email format (e.g. `team-crd@lendflow.tech`) | Identifies individual resource creators for direct cost reviews. |
| `team` | `core-infra`, `credit-scoring`, `underwriting` | Allocates cost directly to specific engineering organizations. |
| `cost_center` | `cc-lending-101`, `cc-ops-202` | Facilitates direct financial chargebacks by corporate accounting. |
| `application` | `lendflow-core-banking`, `loan-processor` | Direct microservice stack cost association. |
| `compliance_scope` | `pci-dss`, `soc2`, `gdpr`, `rbi` | Classifies security boundary controls (e.g., encryption rules). |
| `ttl` | `12h`, `24h`, `infinite` | Dictates clean-up criteria for test resources. |

### 🛡️ Service Control Policy (SCP) for Tag Enforcement
AWS Organizations Service Control Policies enforce tagging boundaries, rejecting resource creation requests missing mandatory tags:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EnforceMandatoryTagsOnEC2andRDS",
      "Effect": "Deny",
      "Action": [
        "ec2:RunInstances",
        "rds:CreateDBInstance",
        "rds:CreateDBCluster"
      ],
      "Resource": [
        "arn:aws:ec2:*:*:instance/*",
        "arn:aws:rds:*:*:db/*",
        "arn:aws:rds:*:*:cluster/*"
      ],
      "Condition": {
        "Null": {
          "aws:RequestTag/business_unit": "true",
          "aws:RequestTag/environment": "true",
          "aws:RequestTag/cost_center": "true",
          "aws:RequestTag/team": "true"
        }
      }
    }
  ]
}
```

---

## 3. Reserved Instance & Savings Plan Strategy

LendFlow adopts a low-risk, high-coverage commitments strategy to maximize compute and RDS discounts:

1. **Compute Savings Plans (EC2 & EKS Nodes)**
   - *Target Coverage*: 75% baseline compute coverage.
   - *Purchase Plan*: 1-Year No-Upfront Compute Savings Plan (yielding a ~28% discount vs. On-Demand).
   - *Dynamic Layer*: The remaining 25% compute represents dynamic scale-out and is handled entirely by **Spot instances** (up to 90% discount).
2. **RDS Reserved Instances**
   - *Target Coverage*: 80% baseline database coverage.
   - *Purchase Plan*: 1-Year No-Upfront Reserved Instance for the production primary write DB (`db.r6g.xlarge` Multi-AZ).

---

## 4. Auto-Scaling Architecture

To eliminate idle provisioning, LendFlow implements dynamic, multi-tier autoscaling:

- **Horizontal Pod Autoscaling (HPA)**: Kubernetes HPAs scale application replicas between 2 and 10 based on CPU (70%) and Memory (80%) targets.
- **EKS Cluster Autoscaler / Karpenter**: Automatically scales EC2 nodes out when pods are pending, and consolidates workloads onto fewer nodes when demand subsides.
- **Aurora Serverless v2**: Development databases scale down to **0.5 ACUs** during idle hours, scaling up instantly during testing runs.

---

## 5. Compliance & Regulatory Controls

LendFlow maintains high-security parameters to meet banking certifications while saving cost:

- **RBI IT Framework Compliance**: All primary, backup, and log assets are locked in **`ap-south-1` (Mumbai)** to meet Indian fintech data localization rules.
- **PCI DSS & SOC 2 Compliance**:
  - All data is encrypted at rest using a dedicated KMS Customer Managed Key (CMK) with auto-rotation.
  - Network segmentation is enforced via Kubernetes **Network Policies**, isolating transactional pods from standard workloads.
- **GDPR Compliance**: S3 bucket lifecycles ensure personal documents are transitioned to Deep Archive and deleted after regulatory retention periods elapse.
- **AWS Config Rules**: Audits and generates security alerts for unencrypted storage volumes, wild-card security groups, and untagged resources.
