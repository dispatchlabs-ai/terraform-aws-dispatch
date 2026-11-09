locals {
  mounted_paths = { data = "/data", tmp = "/tmp", workspace = "/workspace" }
  mounts        = [for name, path in local.mounted_paths : { sourceVolume = name, containerPath = path, readOnly = false }]
  volume_init = {
    name        = "volume-init", image = var.image, essential = false, user = "0:0", entryPoint = ["/bin/sh", "-c"],
    command     = ["mkdir -p /data/home /data/workspace && chown 65532:65532 /data /data/home /data/workspace /tmp /workspace && chmod 0700 /data /data/home /data/workspace /workspace && chmod 1777 /tmp"],
    mountPoints = local.mounts, readonlyRootFilesystem = true
  }
}
resource "aws_ecs_task_definition" "stable" {
  for_each                 = var.image == null ? {} : { backend = local.generated_services.backend }
  family                   = "${var.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "2048"
  execution_role_arn       = aws_iam_role.execution[each.key].arn
  task_role_arn            = aws_iam_role.task[each.key].arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = var.cpu_architecture
  }
  dynamic "volume" {
    for_each = local.mounted_paths
    content { name = volume.key }
  }
  container_definitions = jsonencode([local.volume_init, {
    name             = "backend", image = var.image, essential = true, user = "65532:65532", readonlyRootFilesystem = true,
    command          = ["dispatch-bootstrap", "backend"], mountPoints = local.mounts,
    dependsOn        = [{ containerName = "volume-init", condition = "SUCCESS" }],
    linuxParameters  = { initProcessEnabled = true, capabilities = { drop = ["ALL"] } }, stopTimeout = 120,
    environment      = [for name, value in each.value.environment : { name = name, value = value }],
    secrets          = [for name, arn in each.value.secrets : { name = name, valueFrom = arn }],
    portMappings     = [{ containerPort = 3001, protocol = "tcp" }, { containerPort = 4321, protocol = "tcp" }],
    logConfiguration = { logDriver = "awslogs", options = { awslogs-group = aws_cloudwatch_log_group.this[each.key].name, awslogs-region = data.aws_region.current.region, awslogs-stream-prefix = each.key } }
  }])
  lifecycle {
    precondition {
      condition     = var.application != null
      error_message = "A backend requires central configuration and real authorization."
    }
  }
  tags = local.tags
}
resource "aws_ecs_task_definition" "worker" {
  count                    = var.image == null ? 0 : 1
  family                   = "${var.name}-worker"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.worker_cpu
  memory                   = var.worker_memory
  execution_role_arn       = aws_iam_role.execution["worker"].arn
  task_role_arn            = aws_iam_role.task["worker"].arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = var.cpu_architecture
  }
  volume {
    name = "worker-state"
    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.worker.id
      transit_encryption = "ENABLED"
      authorization_config {
        access_point_id = aws_efs_access_point.worker.id
        iam             = "ENABLED"
      }
    }
  }
  volume { name = "tmp" }
  container_definitions = jsonencode([merge(local.volume_init, { mountPoints = [{ sourceVolume = "worker-state", containerPath = "/data", readOnly = false }, { sourceVolume = "tmp", containerPath = "/tmp", readOnly = false }], command = ["mkdir -p /data/home /data/workspace && chown 65532:65532 /data/home /data/workspace && chmod 1777 /tmp"] }), {
    dependsOn        = [{ containerName = "volume-init", condition = "SUCCESS" }],
    name             = "worker", image = coalesce(var.worker_image, var.image), essential = true, user = "65532:65532",
    command          = ["dispatch-bootstrap", "worker"], readonlyRootFilesystem = true, stopTimeout = 120,
    mountPoints      = [{ sourceVolume = "worker-state", containerPath = "/data", readOnly = false }, { sourceVolume = "tmp", containerPath = "/tmp", readOnly = false }],
    linuxParameters  = { initProcessEnabled = true, capabilities = { drop = ["ALL"] } },
    environment      = [for name, value in local.generated_services.worker.environment : { name = name, value = value }],
    secrets          = [for name, arn in local.generated_services.worker.secrets : { name = name, valueFrom = arn }],
    logConfiguration = { logDriver = "awslogs", options = { awslogs-group = aws_cloudwatch_log_group.this["worker"].name, awslogs-region = data.aws_region.current.region, awslogs-stream-prefix = "worker" } }
  }])
  skip_destroy = true
  tags         = local.tags
}
resource "aws_ecs_service" "stable" {
  for_each        = var.image == null ? {} : { backend = local.generated_services.backend }
  name            = each.key
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.stable[each.key].arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"
  # No overlapping central storage owner, no invented handover protocol.
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  enable_execute_command             = false
  network_configuration {
    subnets          = local.task_subnet_ids
    security_groups  = [aws_security_group.tasks[each.key].id]
    assign_public_ip = local.task_assign_public_ip
  }
  dynamic "load_balancer" {
    for_each = local.backend_alb_enabled ? [1] : []
    content {
      target_group_arn = aws_lb_target_group.backend[0].arn
      container_name   = "backend"
      container_port   = 3001
    }
  }
  dynamic "load_balancer" {
    for_each = local.backend_callback_enabled ? [1] : []
    content {
      target_group_arn = aws_lb_target_group.backend_callback[0].arn
      container_name   = "backend"
      container_port   = 4321
    }
  }
  depends_on = [aws_lb_listener.https, aws_lb_listener_rule.backend_callback, aws_iam_role_policy.execution]
  tags       = local.tags
}
resource "aws_lb" "this" {
  access_logs {
    enabled = true
    bucket  = aws_s3_bucket.access_logs.id
    prefix  = "public"
  }
  depends_on                 = [aws_s3_bucket_policy.access_logs, aws_s3_bucket_server_side_encryption_configuration.access_logs]
  count                      = local.backend_alb_enabled ? 1 : 0
  name                       = var.name
  internal                   = var.internal_alb
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.tasks["alb"].id]
  subnets                    = var.internal_alb ? aws_subnet.private[*].id : aws_subnet.public[*].id
  idle_timeout               = var.idle_timeout_seconds
  drop_invalid_header_fields = true
  tags                       = local.tags
}
resource "aws_lb_target_group" "backend" {
  count                = local.backend_alb_enabled ? 1 : 0
  name                 = "${var.name}-backend"
  port                 = 3001
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = aws_vpc.this.id
  deregistration_delay = var.deregistration_delay_seconds
  health_check {
    path     = "/health"
    protocol = "HTTP"
    matcher  = "200"
  }
  tags = local.tags
}
resource "aws_lb_listener" "https" {
  count             = local.backend_alb_enabled ? 1 : 0
  load_balancer_arn = aws_lb.this[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = local.backend_certificate_arn
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend[0].arn
  }
}
resource "aws_lb_listener_rule" "deny_internal" {
  count        = local.backend_alb_enabled ? 1 : 0
  listener_arn = aws_lb_listener.https[0].arn
  priority     = 1
  condition {
    path_pattern { values = ["/internal", "/internal/*"] }
  }
  action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
      message_body = "Not found"
    }
  }
}

resource "aws_service_discovery_private_dns_namespace" "this" {
  name = "${var.name}.internal"
  vpc  = aws_vpc.this.id
  tags = local.tags
}
