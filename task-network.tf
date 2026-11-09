variable "task_egress" {
  type    = string
  default = "public-ip"
  validation {
    condition     = contains(["public-ip", "nat"], var.task_egress)
    error_message = "Use public-ip or nat."
  }
}
locals {
  task_assign_public_ip = var.task_egress == "public-ip"
  task_subnet_ids       = local.task_assign_public_ip ? aws_subnet.public[*].id : aws_subnet.private[*].id
  shared_private_alb    = var.internal_alb && local.backend_alb_enabled
  control_alb_arn       = try(aws_lb.this[0].arn, null)
  control_alb_dns_name  = try(aws_lb.this[0].dns_name, null)
  control_alb_zone_id   = try(aws_lb.this[0].zone_id, null)
  callback_port         = 8443
}
output "task_subnet_ids" { value = local.task_subnet_ids }
output "task_assign_public_ip" { value = local.task_assign_public_ip }
