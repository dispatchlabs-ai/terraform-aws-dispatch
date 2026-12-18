output "neo_slack_secret_arn" {
  description = "ARN of the created Neo Slack Secrets Manager secret (null if create_neo_slack_secret=false)."
  value       = var.create_neo_slack_secret ? aws_secretsmanager_secret.neo_slack[0].arn : null
}

output "coordinator_environment" {
  description = "Standard ECS container environment entries to merge into a Dispatch Cloud Coordinator task definition."
  value = [
    { name = "SECURITY_SCHEDULES_ENABLED", value = var.security_schedules_enabled ? "true" : "false" },
    { name = "SECURITY_AGENT_MERGE_MODE", value = var.security_merge_mode },
    { name = "SECURITY_SLACK_CHANNEL_ID", value = var.security_slack_channel_id },
    { name = "NEO_ACTIVE_CHANNELS", value = var.neo_active_channels },
  ]
}

output "coordinator_secrets" {
  description = "ECS container secret entry for NEO_SLACK_CREDENTIALS_JSON (empty list if create_neo_slack_secret=false)."
  value = var.create_neo_slack_secret ? [
    { name = "NEO_SLACK_CREDENTIALS_JSON", valueFrom = aws_secretsmanager_secret.neo_slack[0].arn }
  ] : []
}
