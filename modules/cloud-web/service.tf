data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

data "aws_region" "current" {}

# No ECS task role. ECS fetches just this image and the non-owner DB password.
resource "aws_iam_role" "web_execution" {
  name               = "${var.name}-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}
resource "aws_iam_role_policy" "web_execution" {
  name = "web-execution"
  role = aws_iam_role.web_execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
      {
        Effect   = "Allow"
        Action   = ["ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage"]
        Resource = aws_ecr_repository.web.arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.web.arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = aws_secretsmanager_secret.web.arn
      }
    ]
  })
}
resource "aws_ecs_task_definition" "web" {
  count                    = local.enabled ? 1 : 0
  family                   = var.name
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.web_execution.arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }
  container_definitions = jsonencode([{
    name                   = "web"
    image                  = "${aws_ecr_repository.web.repository_url}@${var.image_digest}"
    essential              = true
    readonlyRootFilesystem = true
    portMappings           = [{ containerPort = 4319, protocol = "tcp" }]
    environment = concat([
      { name = "DISPATCH_ORIGIN", value = "https://${var.hostname}" },
      { name = "DATABASE_HOST", value = var.database.host },
      { name = "DATABASE_NAME", value = var.database.name },
      { name = "ALB_ARN", value = var.listener.alb_arn },
      { name = "COGNITO_CLIENT", value = module.access.client_id },
      { name = "COGNITO_ISSUER", value = module.access.issuer },
      { name = "WEB_VIEWER_GROUP", value = var.google.viewer_group },
      { name = "WEB_VIEWER", value = join(",", sort(tolist(var.viewers))) }
      ], length(var.schedule_detail_viewers) == 0 ? [] : [
      { name = "WEB_SCHEDULE_VIEWERS", value = join(",", sort(tolist(var.schedule_detail_viewers))) }
      ], var.installation == null ? [] : [
      { name = "DISPATCH_STORE_NAMESPACE", value = var.installation.namespace },
      { name = "DISPATCH_SOURCE_LABEL", value = var.installation.label }
    ])
    secrets = [{ name = "WEB_DB_PASSWORD", valueFrom = aws_secretsmanager_secret.web.arn }]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.web.name
        awslogs-region        = data.aws_region.current.region
        awslogs-stream-prefix = "dispatch"
      }
    }
  }])
}
resource "aws_ecs_service" "web" {
  count                             = local.enabled ? 1 : 0
  name                              = var.name
  cluster                           = var.cluster_arn
  task_definition                   = aws_ecs_task_definition.web[0].arn
  desired_count                     = 1
  launch_type                       = "FARGATE"
  health_check_grace_period_seconds = 90
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }
  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.web.id]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.web.arn
    container_name   = "web"
    container_port   = 4319
  }
  depends_on = [
    aws_iam_role_policy.web_execution, module.access,
    aws_vpc_security_group_ingress_rule.web_to_database,
    aws_vpc_security_group_egress_rule.web_to_database,
    aws_vpc_security_group_egress_rule.web_to_https
  ]
}
