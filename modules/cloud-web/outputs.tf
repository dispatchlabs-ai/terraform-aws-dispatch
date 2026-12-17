output "repository_url" {
  value = aws_ecr_repository.web.repository_url
}
output "reader_secret_arn" {
  value = aws_secretsmanager_secret.web.arn
}
output "saml" {
  value = {
    entity_id = "urn:amazon:cognito:sp:${aws_cognito_user_pool.web.id}"
    acs_url   = "https://${aws_cognito_user_pool_domain.web.domain}.auth.${data.aws_region.current.region}.amazoncognito.com/saml2/idpresponse"
  }
}
output "url" {
  value = local.enabled ? "https://${var.hostname}" : null
}
output "service_name" {
  value = one(aws_ecs_service.web[*].name)
}
output "priority" {
  value = one(aws_lb_listener_rule.web[*].priority)
}
