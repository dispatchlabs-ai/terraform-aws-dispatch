terraform {
  required_version = ">= 1.12.6, < 2.0.0"
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = ">= 6.67.0, < 7.0.0"
      configuration_aliases = [aws.dns]
    }
  }
}

locals {
  enabled = var.listener != null && var.image_digest != null
}

module "access" {
  source           = "./access"
  name             = var.name
  hostname         = var.hostname
  pool_domain      = var.google.pool_domain
  google           = var.google
  workspace_domain = try(split("@", sort(tolist(var.viewers))[0])[1], "invalid.example")
  cookie_name      = var.cookie_name
  listener = local.enabled ? {
    arn              = var.listener.arn
    priority         = var.listener.priority
    target_group_arn = aws_lb_target_group.web.arn
  } : null
  depends_on = [aws_lb_listener_certificate.web]
}

resource "aws_acm_certificate" "web" {
  domain_name       = var.hostname
  validation_method = "DNS"
  lifecycle {
    create_before_destroy = true
  }
}
resource "aws_route53_record" "web_validation" {
  provider = aws.dns
  zone_id  = var.zone_id
  name     = one(aws_acm_certificate.web.domain_validation_options).resource_record_name
  type     = one(aws_acm_certificate.web.domain_validation_options).resource_record_type
  records  = [one(aws_acm_certificate.web.domain_validation_options).resource_record_value]
  ttl      = 60
}
resource "aws_acm_certificate_validation" "web" {
  certificate_arn         = aws_acm_certificate.web.arn
  validation_record_fqdns = [aws_route53_record.web_validation.fqdn]
}
resource "aws_ecr_repository" "web" {
  name                 = var.name
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration {
    scan_on_push = true
  }
}
resource "aws_secretsmanager_secret" "web" {
  name        = var.reader_secret_name
  description = "Password for the restricted Dispatch history reader"
}
resource "aws_cloudwatch_log_group" "web" {
  name              = "/ecs/${var.name}"
  retention_in_days = 30
}
