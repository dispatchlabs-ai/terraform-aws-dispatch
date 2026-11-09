variable "name" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,19}$", var.name))
    error_message = "Use a 3–20 character lowercase installation name."
  }
}
variable "availability_zones" {
  type = list(string)
  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Supply exactly two distinct availability zones."
  }
}
variable "vpc_cidr" {
  type = string
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "database_instance_class" {
  type    = string
  default = "db.t4g.small"
}
variable "database_engine_version" {
  type    = string
  default = "17"
  validation {
    condition     = can(regex("^17(\\.[0-9]+)?$", var.database_engine_version))
    error_message = "This module uses the PostgreSQL 17 parameter family."
  }
}
variable "database_storage_gib" {
  type    = number
  default = 20
}
variable "log_retention_days" {
  type    = number
  default = 7
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30], var.log_retention_days)
    error_message = "Select short CloudWatch retention: 1, 3, 5, 7, 14 or 30 days."
  }
}
variable "image" {
  description = "Immutable controller OCI registry digest (and worker fallback). Null prepares foundation only."
  type        = string
  default     = null
  validation {
    condition     = var.image == null ? true : can(regex("@sha256:[a-f0-9]{64}$", var.image))
    error_message = "Use an immutable registry digest."
  }
}
variable "worker_image" {
  description = "Optional separate immutable worker image; null retains the controller image."
  type        = string
  default     = null
  validation {
    condition     = var.worker_image == null ? true : can(regex("@sha256:[a-f0-9]{64}$", var.worker_image))
    error_message = "Use an immutable worker registry digest."
  }
}
variable "worker_cpu" {
  description = "Fargate CPU units for new conversation workers. Select an AWS-supported CPU/memory combination; controllers retain their separate baseline."
  type        = string
  default     = "512"
}
variable "worker_memory" {
  description = "Fargate memory in MiB for new conversation workers, paired with worker_cpu."
  type        = string
  default     = "2048"
}
variable "cpu_architecture" {
  type    = string
  default = "ARM64"
  validation {
    condition     = contains(["ARM64", "X86_64"], var.cpu_architecture)
    error_message = "Select ARM64 or X86_64."
  }
}
variable "secret_kms_key_arns" {
  type    = set(string)
  default = []
}
variable "desired_count" {
  description = "Explicit activation after bootstrap and owner checks; never more than one central service owner."
  type        = number
  default     = 0
  validation {
    condition     = contains([0, 1], var.desired_count)
    error_message = "Only zero or one stable service owner is supported."
  }
}
variable "certificate_arn" {
  type    = string
  default = null
}
variable "internal_alb" {
  type    = bool
  default = true
}
variable "client_cidrs" {
  type    = set(string)
  default = []
}
variable "backend_health_check_path" {
  description = "Secret-free Web readiness path."
  type        = string
  default     = "/health"
  validation {
    condition     = startswith(var.backend_health_check_path, "/")
    error_message = "Health check path must start with /."
  }
}
variable "backend_callback_certificate_arn" {
  description = "Optional ACM certificate for callbacks.<name>.internal on the private ALB. Requires the backend ALB. The certificate must match backend_callback_hostname and chain to the workers' configured CA bundle."
  type        = string
  default     = null

}
variable "deregistration_delay_seconds" {
  description = "ALB request-drain allowance. Short values permit interrupted requests; they do not bypass controller ownership."
  type        = number
  default     = 30
  validation {
    condition     = var.deregistration_delay_seconds >= 0 && var.deregistration_delay_seconds <= 3600 && floor(var.deregistration_delay_seconds) == var.deregistration_delay_seconds
    error_message = "Use an integer from 0 to 3600 seconds."
  }
}
variable "idle_timeout_seconds" {
  description = "ALB idle connection timeout, independent of application request bounds and task stop allowance."
  type        = number
  default     = 300
  validation {
    condition     = var.idle_timeout_seconds >= 1 && var.idle_timeout_seconds <= 4000 && floor(var.idle_timeout_seconds) == var.idle_timeout_seconds
    error_message = "Use an integer from 1 to 4000 seconds."
  }
}
variable "image_pull_repository_arns" {
  description = "Additional exact private ECR repository ARNs authorized for image pulls. Public GHCR pulls need no ECR grant."
  type        = set(string)
  default     = []
  validation {
    condition     = alltrue([for arn in var.image_pull_repository_arns : can(regex("^arn:[a-z-]+:ecr:[a-z0-9-]+:[0-9]{12}:repository/[^*?]+$", arn))])
    error_message = "Supply exact ECR repository ARNs, never wildcards."
  }
}
