mock_provider "aws" {
  mock_resource "aws_cloudfront_response_headers_policy" {
    defaults = { id = "example-web-security" }
  }
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:123456789012:certificate/example"
      domain_validation_options = [
        { domain_name = "dispatch.example.com", resource_record_name = "_viewer.dispatch.example.com", resource_record_type = "CNAME", resource_record_value = "_viewer.acm-validations.aws" },
        { domain_name = "origin.dispatch.example.com", resource_record_name = "_origin.dispatch.example.com", resource_record_type = "CNAME", resource_record_value = "_origin.acm-validations.aws" },
        { domain_name = "callbacks.dispatch.example.com", resource_record_name = "_callback.dispatch.example.com", resource_record_type = "CNAME", resource_record_value = "_callback.acm-validations.aws" }
      ]
    }
  }
  mock_resource "aws_cloudfront_function" {
    defaults = { arn = "arn:aws:cloudfront::123456789012:function/example" }
  }
  mock_data "aws_ec2_managed_prefix_list" {
    defaults = { id = "pl-123abc" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { id = "dispatch-example-artifacts", arn = "arn:aws:s3:::dispatch-example-artifacts" }
  }
  mock_resource "aws_subnet" {
    defaults = { id = "subnet-123abc" }
  }
  mock_resource "aws_security_group" {
    defaults = { id = "sg-123abc" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/example" }
  }
  mock_resource "aws_ecr_repository" {
    defaults = { arn = "arn:aws:ecr:us-east-1:123456789012:repository/dispatch-example" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:123456789012:log-group:/dispatch/dispatch-example/example" }
  }
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/example/1234567890123456" }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/example/1234567890123456" }
  }
  mock_resource "aws_lb_listener" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/example/1234567890123456/1234567890123456" }
  }
  mock_resource "aws_ecs_cluster" {
    defaults = { arn = "arn:aws:ecs:us-east-1:123456789012:cluster/example" }
  }
  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws:ecs:us-east-1:123456789012:task-definition/example:1" }
  }
  mock_resource "aws_service_discovery_service" {
    defaults = { arn = "arn:aws:servicediscovery:us-east-1:123456789012:service/srv-example" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_rds_cluster" {
    defaults = {
      endpoint           = "database.example.internal"
      master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:master-example", kms_key_id = "example", secret_status = "active" }]
    }
  }
  mock_resource "aws_db_instance" {
    defaults = {
      address            = "database.example.internal"
      master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:master-example", kms_key_id = "example", secret_status = "active" }]
    }
  }
}

mock_provider "aws" {
  alias = "edge"
  mock_resource "aws_acm_certificate" {
    defaults = { arn = "arn:aws:acm:us-east-1:123456789012:certificate/example" }
  }
}
variables {
  name               = "dispatch-example"
  availability_zones = ["us-east-1a", "us-east-1b"]
  vpc_cidr           = "10.80.0.0/16"
}
run "foundation" {
  command = plan
  assert {
    condition     = length(aws_ecs_service.stable) == 0 && length(aws_ecs_task_definition.worker) == 0
    error_message = "Foundation must not start executors or register worker images."
  }
  assert {
    condition     = aws_rds_cluster.this[0].deletion_protection && aws_rds_cluster.this[0].storage_encrypted
    error_message = "Persistent database must be protected and encrypted."
  }
}
run "reject_unpinned_image" {
  command = plan
  variables { image = "ghcr.io/dispatchlabs-ai/dispatch:latest" }
  expect_failures = [var.image]
}
run "reject_duplicate_zones" {
  command = plan
  variables { availability_zones = ["us-east-1a", "us-east-1a"] }
  expect_failures = [var.availability_zones]
}
run "reject_wildcard_pull_authority" {
  command = plan
  variables { image_pull_repository_arns = ["arn:aws:ecr:us-east-1:123456789012:repository/*"] }
  expect_failures = [var.image_pull_repository_arns]
}
run "reject_unknown_task_egress" {
  command = plan
  variables { task_egress = "unknown" }
  expect_failures = [var.task_egress]
}

# Adapted existing public_images plan to the new application contract.
run "public_images" {
  command = plan
  variables {
    domain                           = { name = "dispatch.example.com", zone_id = "ZEXAMPLE" }
    certificate_arn                  = "arn:aws:acm:us-east-1:123456789012:certificate/example"
    backend_callback_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/example"
    image                            = "ghcr.io/dispatchlabs-ai/dispatch@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    application = {
      origin                  = "https://dispatch.example.com"
      database_url_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:database-example"
      database_ca_pem         = "-----BEGIN CERTIFICATE-----\nexample\n-----END CERTIFICATE-----"
      auth_module             = "/app/authorize.mjs"
      worker_token_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:worker-example"
      central_config          = { runs = [{ id = "example", tokenFile = "/tmp/dispatch-bootstrap/worker-token", agents = [{ id = "helper", description = "Example" }] }] }
      worker_config           = { run = "example", names = ["helper"], definitionsRoot = "/app/definitions", host = { modelProviders = [] } }
    }
  }
  assert {
    condition     = length(aws_ecs_service.stable) == 1 && aws_ecs_service.stable["backend"].desired_count == 0 && aws_ecs_service.stable["backend"].deployment_maximum_percent == 100
    error_message = "Registration must not activate or overlap a central owner."
  }
  assert {
    condition     = toset(keys(aws_vpc_security_group_ingress_rule.database)) == toset(["backend"]) && !contains(values(local.generated_services.worker.secrets), var.application.database_url_secret_arn)
    error_message = "Only central service may receive SQL access; workers connect outbound."
  }
  assert {
    condition     = aws_lb_target_group.backend_callback[0].port == 4321 && one(aws_lb_listener_rule.backend_callback[0].condition).path_pattern[0].values == toset(["/workers"]) && aws_efs_file_system.worker.encrypted
    error_message = "Native worker WebSocket ingress and persistent encrypted work state must be retained."
  }
  assert {
    condition     = aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].response_headers_policy_id == aws_cloudfront_response_headers_policy.web[0].id && aws_cloudfront_response_headers_policy.web[0].security_headers_config[0].content_security_policy[0].override && strcontains(aws_cloudfront_response_headers_policy.web[0].security_headers_config[0].content_security_policy[0].content_security_policy, "img-src 'self' data:")
    error_message = "The actual static document must receive Web's remote-image and framing security policy."
  }

}
