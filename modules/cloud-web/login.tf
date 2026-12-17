# Google Workspace custom SAML app. Public signing certificate, no private key.
locals {
  web_idp            = "https://accounts.google.com/o/saml2"
  google_certificate = join("", regexall("(?m)^[A-Za-z0-9+/=]+$", replace(var.google.signing_certificate, "\r", "")))
}
resource "aws_cognito_identity_provider" "web" {
  user_pool_id  = aws_cognito_user_pool.web.id
  provider_name = var.google.provider_name
  provider_type = "SAML"
  provider_details = {
    IDPSignout   = "false"
    MetadataFile = <<-XML
      <EntityDescriptor xmlns="urn:oasis:names:tc:SAML:2.0:metadata" entityID="${local.web_idp}?idpid=${var.google.idp_id}">
        <IDPSSODescriptor protocolSupportEnumeration="urn:oasis:names:tc:SAML:2.0:protocol">
          <KeyDescriptor use="signing">
            <ds:KeyInfo xmlns:ds="http://www.w3.org/2000/09/xmldsig#">
              <ds:X509Data><ds:X509Certificate>${local.google_certificate}</ds:X509Certificate></ds:X509Data>
            </ds:KeyInfo>
          </KeyDescriptor>
          <NameIDFormat>urn:oasis:names:tc:SAML:1.1:nameid-format:unspecified</NameIDFormat>
          <SingleSignOnService Binding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect" Location="${local.web_idp}/idp?idpid=${var.google.idp_id}"/>
          <SingleSignOnService Binding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST" Location="${local.web_idp}/idp?idpid=${var.google.idp_id}"/>
        </IDPSSODescriptor>
      </EntityDescriptor>
    XML
  }
  attribute_mapping = { email = "email" }
  # Cognito derives these read-only fields from the provider configuration.
  lifecycle {
    ignore_changes = [
      provider_details["ActiveEncryptionCertificate"],
      provider_details["SSORedirectBindingURI"],
    ]
  }
}
resource "aws_cognito_user_pool_client" "web" {
  name                                 = var.name
  user_pool_id                         = aws_cognito_user_pool.web.id
  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  explicit_auth_flows                  = ["ALLOW_REFRESH_TOKEN_AUTH"]
  supported_identity_providers         = [aws_cognito_identity_provider.web.provider_name]
  callback_urls                        = ["https://${var.hostname}/oauth2/idpresponse"]
  read_attributes                      = ["email"]
  write_attributes                     = ["email"]
  prevent_user_existence_errors        = "ENABLED"
  refresh_token_validity               = 1
}
resource "aws_lb_listener_certificate" "web" {
  count           = local.enabled ? 1 : 0
  listener_arn    = var.listener.arn
  certificate_arn = aws_acm_certificate_validation.web.certificate_arn
}
resource "aws_lb_target_group" "web" {
  name                 = var.name
  port                 = 4319
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 25
  health_check {
    path              = "/health"
    matcher           = "200"
    interval          = 15
    healthy_threshold = 2
  }
}
resource "aws_lb_listener_rule" "web" {
  count        = local.enabled ? 1 : 0
  listener_arn = var.listener.arn
  priority     = var.listener.priority
  condition {
    host_header {
      values = [var.hostname]
    }
  }
  action {
    order = 1
    type  = "authenticate-cognito"
    authenticate_cognito {
      user_pool_arn       = aws_cognito_user_pool.web.arn
      user_pool_client_id = aws_cognito_user_pool_client.web.id
      user_pool_domain    = aws_cognito_user_pool_domain.web.domain
      authentication_request_extra_params = {
        identity_provider = aws_cognito_identity_provider.web.provider_name
      }
      scope                      = "openid email profile"
      on_unauthenticated_request = "authenticate"
      session_cookie_name        = var.cookie_name
      session_timeout            = 3600
    }
  }
  action {
    order            = 2
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
  depends_on = [aws_lb_listener_certificate.web]
}
resource "aws_route53_record" "web" {
  count    = local.enabled ? 1 : 0
  provider = aws.dns
  zone_id  = var.zone_id
  name     = var.hostname
  type     = "A"
  alias {
    name                   = var.listener.dns_name
    zone_id                = var.listener.zone_id
    evaluate_target_health = false
  }
  depends_on = [aws_lb_listener_rule.web]
}
