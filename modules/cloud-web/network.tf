resource "aws_security_group" "web" {
  name        = var.name
  description = "Dispatch Web accessible only through the authenticating ALB"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_egress_rule" "alb_to_web" {
  count                        = local.enabled ? 1 : 0
  security_group_id            = var.listener.security_group_id
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 4319
  to_port                      = 4319
}

resource "aws_vpc_security_group_ingress_rule" "alb_to_web" {
  count                        = local.enabled ? 1 : 0
  security_group_id            = aws_security_group.web.id
  referenced_security_group_id = var.listener.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 4319
  to_port                      = 4319
}

resource "aws_vpc_security_group_egress_rule" "web_to_database" {
  security_group_id            = aws_security_group.web.id
  referenced_security_group_id = var.database.security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "web_to_database" {
  security_group_id            = var.database.security_group_id
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "alb_to_cognito" {
  count             = local.enabled ? 1 : 0
  security_group_id = var.listener.security_group_id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "web_to_https" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}
