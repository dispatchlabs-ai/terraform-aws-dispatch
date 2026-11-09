# Native worker workspaces and immutable artifact bytes survive process/container
# replacement. This volume is not execution authority; PG reservations still fence
# replacement until the exact previous executor is confirmed stopped.
resource "aws_efs_file_system" "worker" {
  encrypted = true
  tags      = local.tags
  lifecycle { prevent_destroy = true }
}
resource "aws_security_group" "worker_state" {
  name_prefix = "${var.name}-state-"
  vpc_id      = aws_vpc.this.id
  tags        = local.tags
}
resource "aws_vpc_security_group_ingress_rule" "worker_state" {
  security_group_id            = aws_security_group.worker_state.id
  referenced_security_group_id = aws_security_group.tasks["worker"].id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
}
resource "aws_vpc_security_group_egress_rule" "worker_state" {
  security_group_id            = aws_security_group.tasks["worker"].id
  referenced_security_group_id = aws_security_group.worker_state.id
  ip_protocol                  = "tcp"
  from_port                    = 2049
  to_port                      = 2049
}
resource "aws_efs_mount_target" "worker" {
  count           = 2
  file_system_id  = aws_efs_file_system.worker.id
  subnet_id       = aws_subnet.private[count.index].id
  security_groups = [aws_security_group.worker_state.id]
}
resource "aws_efs_access_point" "worker" {
  file_system_id = aws_efs_file_system.worker.id
  posix_user {
    uid = 65532
    gid = 65532
  }
  root_directory {
    path = "/native-worker"
    creation_info {
      owner_uid   = 65532
      owner_gid   = 65532
      permissions = "0700"
    }
  }
  tags = local.tags
}
resource "aws_iam_role_policy" "worker_state" {
  role = aws_iam_role.task["worker"].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Allow", Action = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"], Resource = aws_efs_file_system.worker.arn,
    Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.worker.arn }, Bool = { "aws:SecureTransport" = "true" } }
  }] })
}
resource "aws_efs_file_system_policy" "worker" {
  file_system_id = aws_efs_file_system.worker.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect    = "Deny", Principal = "*", Action = "elasticfilesystem:*", Resource = aws_efs_file_system.worker.arn,
    Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }, {
    Effect    = "Allow", Principal = { AWS = aws_iam_role.task["worker"].arn }, Action = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"], Resource = aws_efs_file_system.worker.arn,
    Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.worker.arn } }
  }] })
}
output "worker_filesystem_id" { value = aws_efs_file_system.worker.id }
