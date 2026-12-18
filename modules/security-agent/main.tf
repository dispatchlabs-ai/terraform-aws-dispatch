terraform {
  required_version = ">= 1.12.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

resource "aws_secretsmanager_secret" "neo_slack" {
  count                   = var.create_neo_slack_secret ? 1 : 0
  name                    = var.neo_slack_secret_name
  description             = "Dedicated Neo Slack Socket Mode botToken and appToken JSON for ${var.name}"
  recovery_window_in_days = var.secret_recovery_window_in_days
  tags                    = var.tags
}

resource "aws_iam_role_policy" "coordinator_neo_slack_secret" {
  count = var.create_neo_slack_secret && var.coordinator_execution_role_name != null ? 1 : 0
  name  = "${var.name}-neo-slack-secret"
  role  = var.coordinator_execution_role_name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadNeoSlackSecret"
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = aws_secretsmanager_secret.neo_slack[0].arn
      }
    ]
  })
}

locals {
  inspector_statements = concat(
    var.enable_local_inspector ? [
      {
        Sid    = "InspectorReadOnly"
        Effect = "Allow"
        Action = [
          "inspector2:BatchGetAccountStatus",
          "inspector2:BatchGetFindingDetails",
          "inspector2:GetDelegatedAdminAccount",
          "inspector2:GetFindingsReportStatus",
          "inspector2:ListCoverage",
          "inspector2:ListCoverageStatistics",
          "inspector2:ListFindingAggregations",
          "inspector2:ListFindings",
          "inspector2:ListMembers",
        ]
        Resource = "*"
      },
      {
        Sid    = "EcrAndEcsDiscoveryReadOnly"
        Effect = "Allow"
        Action = [
          "ecr:DescribeImageScanFindings",
          "ecr:DescribeImages",
          "ecr:DescribeRepositories",
          "ecs:DescribeTasks",
          "ecs:ListClusters",
          "ecs:ListTasks",
        ]
        Resource = "*"
      }
    ] : [],
    length(var.cross_account_inspector_role_arns) > 0 ? [
      {
        Sid      = "AssumeCrossAccountInspectorRoles"
        Effect   = "Allow"
        Action   = "sts:AssumeRole"
        Resource = var.cross_account_inspector_role_arns
      }
    ] : [],
  )
}

resource "aws_iam_role_policy" "worker_inspector_readonly" {
  count = var.worker_role_name != null && length(local.inspector_statements) > 0 ? 1 : 0
  name  = "${var.name}-neo-inspector-readonly"
  role  = var.worker_role_name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.inspector_statements
  })
}

resource "aws_ecr_lifecycle_policy" "managed_repos" {
  for_each   = toset(var.ecr_repository_names)
  repository = each.value
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after ${var.ecr_untagged_expire_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.ecr_untagged_expire_days
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Retain only the ${var.ecr_max_image_count} most recent images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.ecr_max_image_count
        }
        action = { type = "expire" }
      }
    ]
  })
}
