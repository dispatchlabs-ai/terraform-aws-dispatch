mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/web-execution" }
  }
  mock_resource "aws_cognito_user_pool" {
    defaults = { arn = "arn:aws:cognito-idp:us-west-2:123456789012:userpool/us-west-2_Example" }
  }
  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-west-2:123456789012:targetgroup/example/1111111111111111" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-west-2" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-west-2:123456789012:certificate/11111111-1111-1111-1111-111111111111"
      domain_validation_options = [{
        domain_name           = "dispatch.example.org"
        resource_record_name  = "_validation.dispatch.example.org"
        resource_record_type  = "CNAME"
        resource_record_value = "_validation.acm-validations.aws"
      }]
    }
  }
}
mock_provider "aws" {
  alias = "dns"
}
variables {
  name               = "example-web"
  hostname           = "dispatch.example.org"
  zone_id            = "Z0123456789"
  cluster_arn        = "arn:aws:ecs:us-west-2:123456789012:cluster/example"
  vpc_id             = "vpc-00000000000000001"
  private_subnet_ids = ["subnet-00000000000000001", "subnet-00000000000000002"]
  database           = { host = "db.example.org", name = "dispatch", security_group_id = "sg-00000000000000001" }
  reader_secret_name = "example/web-reader"
  viewers            = ["viewer@example.org"]
  installation       = { namespace = "example", label = "Example" }
  google = {
    idp_id              = "example"
    signing_certificate = "-----BEGIN CERTIFICATE-----\nZXhhbXBsZQ==\n-----END CERTIFICATE-----"
    pool_domain         = "example-web"
  }
  listener = {
    arn               = "arn:aws:elasticloadbalancing:us-west-2:123456789012:listener/app/example/1111111111111111/2222222222222222"
    alb_arn           = "arn:aws:elasticloadbalancing:us-west-2:123456789012:loadbalancer/app/example/1111111111111111"
    security_group_id = "sg-00000000000000002"
    dns_name          = "lb.example.org"
    zone_id           = "Z0123456789"
    priority          = 5
  }
}

run "bootstrap" {
  command = plan
  assert {
    condition     = length(aws_lb_listener_rule.web) == 0 && length(aws_route53_record.web) == 0 && length(aws_ecs_service.web) == 0 && output.url == null
    error_message = "Do not publish a Web endpoint until the image is available."
  }
}
run "workspace_reader" {
  command = plan
  variables {
    image_digest = "sha256:1111111111111111111111111111111111111111111111111111111111111111"
  }
  assert {
    condition = (
      one(one(aws_lb_listener_rule.web[0].condition).host_header).values == toset([var.hostname]) &&
      aws_lb_listener_rule.web[0].action[0].type == "authenticate-cognito" &&
      aws_lb_listener_rule.web[0].action[0].authenticate_cognito[0].on_unauthenticated_request == "authenticate" &&
      aws_lb_listener_rule.web[0].action[1].type == "forward" &&
      aws_cognito_user_pool_client.web.supported_identity_providers == toset(["Workspace"]) &&
      aws_cognito_user_pool_client.web.callback_urls == toset(["https://dispatch.example.org/oauth2/idpresponse"])
    )
    error_message = "Only the dedicated host may forward, after Workspace authentication."
  }
  assert {
    condition = (
      aws_ecs_service.web[0].network_configuration[0].assign_public_ip == false &&
      aws_vpc_security_group_ingress_rule.alb_to_web[0].referenced_security_group_id == var.listener.security_group_id &&
      aws_vpc_security_group_ingress_rule.web_to_database.security_group_id == var.database.security_group_id &&
      aws_ecr_repository.web.image_tag_mutability == "IMMUTABLE"
    )
    error_message = "Keep the observer private and limited to the intended DB security group."
  }
}
run "reject_open_viewer" {
  command = plan
  variables {
    viewers = ["*@example.org"]
  }
  expect_failures = [var.viewers]
}
run "reject_mutable_image" {
  command = plan
  variables {
    image_digest = "latest"
  }
  expect_failures = [var.image_digest]
}

run "reject_unassigned_reader" {
  command = plan
  variables {
    schedule_detail_viewers = ["unassigned@example.org"]
  }
  expect_failures = [var.schedule_detail_viewers]
}
