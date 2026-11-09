resource "aws_security_group" "tasks" {
  for_each    = toset(["backend", "worker", "alb"])
  name_prefix = "${var.name}-${each.key}-"
  vpc_id      = aws_vpc.this.id
  tags        = local.tags
}
resource "aws_vpc_security_group_ingress_rule" "database" {
  for_each                     = toset(["backend"])
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.tasks[each.key].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
resource "aws_vpc_security_group_egress_rule" "database" {
  for_each                     = toset(["backend"])
  security_group_id            = aws_security_group.tasks[each.key].id
  referenced_security_group_id = aws_security_group.database.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
locals {
  private_flows = {
    alb_backend      = { from = "alb", to = "backend", port = 3001 }
    worker_callback  = { from = "worker", to = "alb", port = 8443 }
    callback_backend = { from = "alb", to = "backend", port = 4321 }
  }
}
resource "aws_vpc_security_group_ingress_rule" "private" {
  for_each                     = local.private_flows
  security_group_id            = aws_security_group.tasks[each.value.to].id
  referenced_security_group_id = aws_security_group.tasks[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}
resource "aws_vpc_security_group_egress_rule" "private" {
  for_each                     = local.private_flows
  security_group_id            = aws_security_group.tasks[each.value.from].id
  referenced_security_group_id = aws_security_group.tasks[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}
resource "aws_vpc_security_group_egress_rule" "https" {
  for_each          = toset(["backend", "worker"])
  security_group_id = aws_security_group.tasks[each.key].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
resource "aws_vpc_security_group_ingress_rule" "clients" {
  for_each          = var.client_cidrs
  security_group_id = aws_security_group.tasks["alb"].id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
locals {
  task_trust = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Principal = { Service = "ecs-tasks.amazonaws.com" }, Action = "sts:AssumeRole",
    Condition = {
      StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id },
      ArnLike      = { "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*" }
    }
  }] })
}
resource "aws_iam_role" "execution" {
  for_each           = toset(["backend", "worker"])
  name_prefix        = "${var.name}-${each.key}-exec-"
  assume_role_policy = local.task_trust
  tags               = local.tags
}
resource "aws_iam_role" "task" {
  for_each           = toset(["backend", "worker"])
  name_prefix        = "${var.name}-${each.key}-"
  assume_role_policy = local.task_trust
  tags               = local.tags
}
resource "aws_iam_role_policy" "execution" {
  for_each = toset(["backend", "worker"])
  role     = aws_iam_role.execution[each.key].id
  policy = jsonencode({ Version = "2012-10-17", Statement = concat([
    { Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
    { Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage"], Resource = concat([aws_ecr_repository.this.arn], tolist(var.image_pull_repository_arns)) },
    { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.this[each.key].arn}:*" }
    ], var.application == null ? [] : (length(local.generated_services[each.key].secrets) == 0 ? [] : [
      { Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = distinct(values(local.generated_services[each.key].secrets)) }
    ]), length(var.secret_kms_key_arns) == 0 ? [] : [
    { Effect = "Allow", Action = ["kms:Decrypt"], Resource = tolist(var.secret_kms_key_arns), Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${data.aws_region.current.region}.amazonaws.com" } } }
  ]) })
}
resource "aws_iam_role_policy" "backend" {
  role = aws_iam_role.task["backend"].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = "${aws_s3_bucket.artifacts.arn}/artifacts/*"
  }] })
}
