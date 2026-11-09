output "service_cluster_arn" { value = aws_ecs_cluster.this.arn }
output "worker_cluster_arn" { value = aws_ecs_cluster.workers.arn }
output "worker_task_definition_arn" { value = try(aws_ecs_task_definition.worker[0].arn, null) }
output "worker_security_group_id" { value = aws_security_group.tasks["worker"].id }
output "database_address" { value = local.database_address }
output "database_master_secret_arn" { value = local.database_master_secret_arn }
output "artifact_bucket" { value = aws_s3_bucket.artifacts.id }
output "ecr_repository_url" { value = aws_ecr_repository.this.repository_url }
output "alb_dns_name" { value = try(aws_lb.this[0].dns_name, null) }
output "backend_callback_hostname" { value = local.backend_callback_hostname }
output "backend_callback_url" { value = local.backend_callback_enabled ? "https://${local.backend_callback_hostname}:8443" : null }
output "task_role_arns" { value = { for key, role in aws_iam_role.task : key => role.arn } }
