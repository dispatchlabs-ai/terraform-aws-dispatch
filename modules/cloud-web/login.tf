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
  depends_on = [module.access]
}
