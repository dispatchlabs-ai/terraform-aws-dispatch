# Dispatch Security Agent Addon (`modules/security-agent`)

Reusable Terraform/OpenTofu addon module for onboarding **Neo** (`@dispatch/roles/neo`) into any Dispatch Cloud Coordinator deployment.

## What It Provisions

- **Dedicated Neo Slack secret container** (`aws_secretsmanager_secret.neo_slack`) and optional execution-role read permission.
- **Read-only AWS Inspector v2 + ECR + ECS discovery IAM policy** attached to the existing ECS worker task role, with optional cross-account `sts:AssumeRole` ARNs.
- **Standardized ECR lifecycle policies** (default: expire untagged images after 3 days, retain 5 most recent images) so AWS Inspector does not accumulate thousands of stale-image findings.
- **Ready-to-merge ECS task definition outputs** (`coordinator_environment` and `coordinator_secrets`).

## Example

```hcl
module "neo_security" {
  source = "git::https://github.com/dispatchlabs-ai/terraform-aws-dispatch.git//modules/security-agent?ref=main"

  name                            = "acme-dispatch"
  worker_role_name                = aws_iam_role.worker.name
  coordinator_execution_role_name = aws_iam_role.coordinator_execution.name
  neo_slack_secret_name           = "acme-dispatch/neo-slack"
  security_slack_channel_id       = "C0123456789"
  ecr_repository_names            = ["acme-agents-control", "acme-agents-worker"]
}
```
