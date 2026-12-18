mock_provider "aws" {}

run "default_security_addon" {
  command = plan

  variables {
    name                              = "demo-dispatch"
    worker_role_name                  = "demo-dispatch-worker"
    coordinator_execution_role_name   = "demo-dispatch-coordinator-execution"
    neo_slack_secret_name             = "demo-dispatch/neo-slack"
    security_slack_channel_id         = "C0123456789"
    ecr_repository_names              = ["demo-control", "demo-worker"]
    cross_account_inspector_role_arns = ["arn:aws:iam::111122223333:role/dispatch-agent-inspector-readonly"]
  }

  assert {
    condition     = length(aws_secretsmanager_secret.neo_slack) == 1
    error_message = "Expected dedicated Neo Slack secret container to be planned."
  }

  assert {
    condition     = length(aws_iam_role_policy.worker_inspector_readonly) == 1
    error_message = "Expected worker Inspector read-only IAM policy to be planned."
  }

  assert {
    condition     = length(aws_ecr_lifecycle_policy.managed_repos) == 2
    error_message = "Expected ECR lifecycle policies for both repositories."
  }

  assert {
    condition     = length(output.coordinator_environment) == 4
    error_message = "Expected 4 standard coordinator environment entries."
  }
}

run "reject_invalid_merge_mode" {
  command = plan

  variables {
    name                      = "demo-dispatch"
    security_slack_channel_id = "C0123456789"
    security_merge_mode       = "unsafe-all"
  }

  expect_failures = [var.security_merge_mode]
}
