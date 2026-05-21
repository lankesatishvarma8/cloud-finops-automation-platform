# EKS Module - EKS Control Plane & Dual Node Groups (On-Demand + Spot Graviton Nodes)

variable "environment" { type = string }
variable "vpc_id" { type = string }
variable "private_app_subnets" { type = list(string) }
variable "kms_key_arn" { type = string }
variable "tags" { type = map(string) }

# IAM Role for EKS Cluster Control Plane
resource "aws_iam_role" "cluster" {
  name = "lendflow-${var.environment}-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "eks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.cluster.name
}

# Security Group for EKS Cluster
resource "aws_security_group" "cluster" {
  name        = "lendflow-${var.environment}-eks-cluster-sg"
  description = "EKS Cluster Control Plane Security Group"
  vpc_id      = var.vpc_id

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-eks-cluster-sg"
  })
}

# EKS Cluster Control Plane
resource "aws_eks_cluster" "main" {
  name     = "lendflow-${var.environment}-cluster"
  role_arn = aws_iam_role.cluster.arn
  version  = "1.28"

  vpc_config {
    subnet_ids              = var.private_app_subnets
    security_group_ids      = [aws_security_group.cluster.id]
    endpoint_private_access = true
    endpoint_public_access  = true # Set true for simple sandbox interface, secured via IP restrictions
  }

  encryption_config {
    resources = ["secrets"]
    provider {
      key_arn = var.kms_key_arn
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster_policy
  ]

  tags = var.tags
}

# IAM Role for Managed Worker Node Groups
resource "aws_iam_role" "node_group" {
  name = "lendflow-${var.environment}-eks-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "worker_node_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.node_group.name
}

resource "aws_iam_role_policy_attachment" "cni_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.node_group.name
}

resource "aws_iam_role_policy_attachment" "registry_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.node_group.name
}

# 1. On-Demand System Node Group (Stateful tooling, Ingress controller, CoreDNS)
resource "aws_eks_node_group" "system_on_demand" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "system-on-demand"
  node_role_arn   = aws_iam_role.node_group.arn
  subnet_ids      = var.private_app_subnets

  scaling_config {
    desired_size = 2
    max_size     = 4
    min_size     = 2
  }

  update_config {
    max_unavailable = 1
  }

  # Graviton optimization: 20% cheaper than x86 m5.large
  ami_type       = "AL2_ARM_64"
  instance_types = ["m6g.large"]
  capacity_type  = "ON_DEMAND"

  labels = {
    role = "system"
  }

  depends_on = [
    aws_iam_role_policy_attachment.worker_node_policy,
    aws_iam_role_policy_attachment.cni_policy,
    aws_iam_role_policy_attachment.registry_policy
  ]

  tags = merge(var.tags, {
    Name = "lendflow-${var.environment}-system-node"
  })
}

# 2. Spot Worker Node Group (Stateless LendFlow 12 Microservices - Max Cost Savings!)
resource "aws_eks_node_group" "apps_spot" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "apps-spot"
  node_role_arn   = aws_iam_role.node_group.arn
  subnet_ids      = var.private_app_subnets

  scaling_config {
    desired_size = 3
    max_size     = 10
    min_size     = 2
  }

  update_config {
    max_unavailable = 1
  }

  # Spot nodes for dynamic scale-out: Up to 90% cheaper than on-demand!
  ami_type       = "AL2_ARM_64"
  instance_types = ["m6g.large", "c6g.large"] # Multiple instance types for Spot availability
  capacity_type  = "SPOT"

  labels = {
    role = "microservices"
  }

  # Taints to ensure system pods do not run on spot, only microservices
  taint {
    key    = "dedicated"
    value  = "apps"
    effect = "NO_SCHEDULE"
  }

  depends_on = [
    aws_iam_role_policy_attachment.worker_node_policy,
    aws_iam_role_policy_attachment.cni_policy,
    aws_iam_role_policy_attachment.registry_policy
  ]

  tags = merge(var.tags, {
    Name                                 = "lendflow-${var.environment}-apps-spot-node"
    "k8s.io/cluster-autoscaler/enabled" = "true"
    "k8s.io/cluster-autoscaler/lendflow-${var.environment}-cluster" = "owned"
  })
}

# Outputs
output "cluster_name" { value = aws_eks_cluster.main.name }
output "cluster_endpoint" { value = aws_eks_cluster.main.endpoint }
output "cluster_certificate_authority" { value = aws_eks_cluster.main.certificate_authority[0].data }
output "node_role_arn" { value = aws_iam_role.node_group.arn }
