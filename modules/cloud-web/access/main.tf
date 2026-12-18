terraform {
  required_version = ">= 1.12.6, < 2.0.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 5.100.0, < 7.0.0" }
  }
}
variable "name" { type = string }
variable "pool_domain" { type = string }
output "saml" {
  value = {
    entity_id = "urn:amazon:cognito:sp:${aws_cognito_user_pool.web.id}"
    acs_url   = "https://${aws_cognito_user_pool_domain.web.domain}.auth.${split(":", aws_cognito_user_pool.web.arn)[3]}.amazoncognito.com/saml2/idpresponse"
  }
}
variable "hostname" {
  description = "Dedicated DNS hostname, without scheme or path."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]+[.][a-z]+$", var.hostname))
    error_message = "Use one lowercase DNS hostname without wildcards."
  }
}
variable "google" {
  description = "Google Workspace SAML settings and public PEM certificate."
  type = object({
    idp_id              = string
    provider_name       = optional(string, "Workspace")
    signing_certificate = string
  })
  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]+$", var.google.idp_id)) && can(regex("(?s)^-----BEGIN CERTIFICATE-----[a-zA-Z0-9+/=\\s]+-----END CERTIFICATE-----$", trimspace(var.google.signing_certificate)))
    error_message = "Supply the Google IdP ID and a single public signing certificate in PEM format."
  }
}
variable "cookie_name" {
  type        = string
  description = "Unique ALB session cookie for this application."
  default     = "DispatchWebSession"
}

variable "listener" {
  description = "HTTPS listener and private Web target. Leave null until the application verifies ALB identities."
  type = object({
    arn              = string
    priority         = number
    target_group_arn = string
  })
  default = null
}
variable "workspace_domain" {
  description = "Workspace email domain for the default restricted access groups."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]+[.][a-z]+$", var.workspace_domain))
    error_message = "Supply a lowercase Workspace email domain."
  }
}
locals {
  groups = {
    admin   = { name = "Dispatch Admins", email = "dispatch-admins@${var.workspace_domain}" }
    manager = { name = "Dispatch Managers", email = "dispatch-managers@${var.workspace_domain}" }
    viewer  = { name = "Dispatch Viewers", email = "dispatch-viewers@${var.workspace_domain}" }
  }
}
output "client_id" { value = aws_cognito_user_pool_client.web.id }
output "issuer" { value = "https://${aws_cognito_user_pool.web.endpoint}" }
output "priority" { value = one(aws_lb_listener_rule.web[*].priority) }
output "cookie_name" { value = var.cookie_name }
output "logout_url" {
  value = "https://${aws_cognito_user_pool_domain.web.domain}.auth.${split(":", aws_cognito_user_pool.web.arn)[3]}.amazoncognito.com/logout?client_id=${aws_cognito_user_pool_client.web.id}&logout_uri=${urlencode(one(aws_cognito_user_pool_client.web.logout_urls))}"
}

output "groups" {
  description = "Create restricted groups in Workspace. Assign only the groups for this application's roles."
  value       = local.groups
}

variable "usage_grants" {
  description = "Exact primary emails and permitted usage scopes. Only an explicit company admin may edit budgets."
  type = map(object({
    name  = string
    role  = string
    scope = string
    label = string
  }))
  default = {}
  validation {
    condition = alltrue([for email, grant in var.usage_grants :
      email == lower(email) && can(regex("^[^@,\\s*]+@", email)) && endswith(email, "@${var.workspace_domain}") &&
      length(split("@", email)) == 2 && trimspace(grant.name) != "" && trimspace(grant.label) != "" &&
      ((grant.role == "admin" && grant.scope == "_company") ||
      (grant.role == "manager" && can(regex("^[a-z0-9][a-z0-9-]*$", grant.scope))))
    ])
    error_message = "Use exact Workspace emails with an admin company grant or manager single-agent grant."
  }
}
output "usage_grants" {
  description = "Pass to the application as private configuration. Require the matching verified email and signed group name on each request."
  value       = { for email, grant in var.usage_grants : email => merge(grant, { group = try(local.groups[grant.role].name, null) }) }
}
