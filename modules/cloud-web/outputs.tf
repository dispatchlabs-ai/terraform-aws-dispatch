output "repository_url" {
  value = aws_ecr_repository.web.repository_url
}
output "reader_secret_arn" {
  value = aws_secretsmanager_secret.web.arn
}
output "saml" { value = module.access.saml }
output "viewer_group" {
  value = var.google.viewer_group
}
output "url" {
  value = local.enabled ? "https://${var.hostname}" : null
}
output "service_name" {
  value = one(aws_ecs_service.web[*].name)
}
output "priority" {
  value = module.access.priority
}
