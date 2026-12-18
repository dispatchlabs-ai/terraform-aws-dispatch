mock_provider "aws" {
  mock_resource "aws_cognito_user_pool" {
    defaults = { arn = "arn:aws:cognito-idp:us-west-2:123456789012:userpool/us-west-2_Example" }
  }
}
variables {
  name             = "example"
  hostname         = "dispatch.example.org"
  workspace_domain = "example.org"
  pool_domain      = "example-web"
  google = {
    idp_id              = "example"
    signing_certificate = "-----BEGIN CERTIFICATE-----\nZXhhbXBsZQ==\n-----END CERTIFICATE-----"
  }
}
run "offline" {
  command = plan
  assert {
    condition     = length(aws_lb_listener_rule.web) == 0 && output.groups.manager.email == "dispatch-managers@example.org" && output.groups.admin.name == "Dispatch Admins"
    error_message = "Create role group definitions before opening the listener."
  }
}
run "authenticated_web" {
  command = plan
  variables {
    listener = {
      arn              = "arn:aws:elasticloadbalancing:us-west-2:123456789012:listener/app/example/1111111111111111/2222222222222222"
      target_group_arn = "arn:aws:elasticloadbalancing:us-west-2:123456789012:targetgroup/example/1111111111111111"
      priority         = 9
    }
  }
  assert {
    condition = (
      one(one(aws_lb_listener_rule.web[0].condition).host_header).values == toset([var.hostname]) &&
      aws_lb_listener_rule.web[0].action[0].type == "authenticate-cognito" &&
      aws_lb_listener_rule.web[0].action[0].authenticate_cognito[0].on_unauthenticated_request == "authenticate" &&
      aws_lb_listener_rule.web[0].action[1].type == "forward" &&
      aws_lb_listener_rule.web[0].action[0].authenticate_cognito[0].session_timeout == 3600 &&
      aws_lb_listener_rule.web[0].action[0].authenticate_cognito[0].scope == "openid" &&
      aws_cognito_identity_provider.web.attribute_mapping["custom:access"] == "groups" &&
      aws_cognito_user_pool_client.web.read_attributes == toset(["email", "custom:access"]) &&
      aws_cognito_user_pool_client.web.supported_identity_providers == toset(["Workspace"]) &&
      aws_cognito_user_pool_client.web.callback_urls == toset(["https://dispatch.example.org/oauth2/idpresponse"])
    )
    error_message = "Only the dedicated host may forward, after Workspace authentication."
  }
}
run "reject_wildcard" {
  command = plan
  variables { hostname = "*.example.org" }
  expect_failures = [var.hostname]
}

run "manager" {
  command = plan
  variables {
    usage_grants = { "manager@example.org" = { name = "Example", role = "manager", scope = "agent", label = "Agent" } }
  }
  assert {
    condition     = output.usage_grants["manager@example.org"].group == "Dispatch Managers"
    error_message = "The agent grant must also require the manager group."
  }
}
run "reject_company_manager" {
  command = plan
  variables {
    usage_grants = { "manager@example.org" = { name = "Example", role = "manager", scope = "_company", label = "Company" } }
  }
  expect_failures = [var.usage_grants]
}
