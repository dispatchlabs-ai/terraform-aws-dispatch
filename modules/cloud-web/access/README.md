# Workspace sign-in for Dispatch Web

Use this module with a dedicated HTTPS host and an existing private Web target. It creates a protected Cognito pool, its domain, a Google Workspace SAML provider, a code-flow client and an authenticated ALB listener rule. It needs no coordinator, database, Google administrator token or private signing key. Protect Terraform state as it contains the generated client secret.

## Configure one customer

1. In Google Admin create a custom SAML app. Leave access off for everyone. Get the Google IdP ID and a current public PEM signing certificate. In the private installation repository pin this module to a reviewed commit. Apply without a listener to get the service provider values. The HTTPS certificate, private target, ALB egress to Cognito and DNS belong to the caller.

```hcl
module "web_access" {
  source           = "./modules/cloud-web/access"
  name             = "example-web"
  pool_domain      = "example-web-unique"
  hostname         = "dispatch.example.org"
  workspace_domain = "example.org"
  google = {
    idp_id              = var.workspace_id
    signing_certificate = file("workspace.pem")
  }
  usage_grants = {
    "admin@example.org"   = { name = "Example Admin", role = "admin", scope = "_company", label = "Company" }
    "manager@example.org" = { name = "Example Manager", role = "manager", scope = "editor", label = "Editor" }
  }
  # After setup, add the authenticated rule.
  # listener = { arn = var.https_listener_arn, priority = 20, target_group_arn = var.target_group_arn }
}
output "saml" { value = module.web_access.saml }
output "groups" { value = module.web_access.groups }
```

2. Enter the `saml` output's ACS URL and entity ID in Google Admin. Choose primary email as Name ID, map Primary email to `email` and map membership in just the assigned groups to `groups`. Create invite-only internal groups with the exact names and addresses from `groups`. For usage, enable only Dispatch Admins and Dispatch Managers. Assign a person to one group and their matching explicit grant. Keep other employees unassigned. For the conversation reader use its separate viewer group. Google Admin owns provisioning and app assignments.
3. Use [the shared verifier](../image/auth.mjs) with `aws-jwt-verify` installed. Configure `ALB_ARN`, `COGNITO_CLIENT` and `COGNITO_ISSUER` from the load balancer and module outputs `client_id` and `issuer`. Verify each request using `verifiedIdentity(headers, makeVerifier(config))`. Reject missing or ambiguous identities. Match the returned primary email with an own key in `usage_grants` and the exact signed group display name with that grant's `group`. Enforce the grant's scope on the server for every report, work item, portrait and write. Only the explicit company admin may change budgets. The grants default to empty.
4. Attach the listener only after verification is enabled. The module authenticates before forwarding on the exact hostname. Verify anonymous redirects, authorized access and removal. Restrict target invocation to the intended ALB. On logout expire the cookie named by `cookie_name` and its shards, then navigate to `logout_url`. Provide a static signed-out response at `/signed-out` ahead of the auth rule, with no access to the application.
5. Remove both the application grant and the Workspace membership when revoking access. The app grant controls the next request even during a one-hour ALB session. Directory updates and existing federated sessions can lag. Apply the customer's MFA policy in Workspace and rotate its public SAML certificate before expiry.
