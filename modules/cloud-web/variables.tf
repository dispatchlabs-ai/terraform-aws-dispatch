variable "name" {
  description = "Unique resource name for this Web deployment."
  type        = string
  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{0,30}[a-zA-Z0-9]$", var.name))
    error_message = "Use 2 to 32 alphanumeric characters or interior hyphens."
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
variable "zone_id" {
  description = "Route 53 hosted zone in the aws.dns provider account."
  type        = string
}
variable "vpc_id" {
  type = string
}
variable "cluster_arn" {
  type = string
}
variable "private_subnet_ids" {
  type = list(string)
}
variable "database" {
  description = "Dedicated Dispatch PostgreSQL database with a provisioned read-only user. No passwords."
  type        = object({ host = string, name = string, security_group_id = string })
}
variable "reader_secret_name" {
  description = "Name of the Secrets Manager secret the module creates. Supply the password outside Terraform."
  type        = string
}
variable "google" {
  description = "Google Workspace SAML settings and public PEM certificate. The pool domain is a regional Cognito domain prefix."
  type = object({
    pool_domain         = string
    viewer_group        = optional(string, "Dispatch Viewers")
    idp_id              = string
    provider_name       = optional(string, "Workspace")
    signing_certificate = string
  })
  validation {
    condition     = can(regex("^[^,\\[\\]*]+$", trimspace(var.google.viewer_group))) && can(regex("^[a-zA-Z0-9_-]+$", var.google.idp_id)) && can(regex("(?s)^-----BEGIN CERTIFICATE-----[a-zA-Z0-9+/=\\s]+-----END CERTIFICATE-----$", trimspace(var.google.signing_certificate)))
    error_message = "Supply the Google IdP ID and a single public signing certificate in PEM format. Use the exact Workspace viewer group name."
  }
}
variable "viewers" {
  description = "Explicit Google primary email addresses. Also restrict membership in Workspace."
  type        = set(string)
  validation {
    condition     = length(var.viewers) > 0 && alltrue([for v in var.viewers : v == lower(v) && can(regex("^[^@,\\s*]+@[^@,\\s*]+[.][a-z]+$", v))])
    error_message = "Provide at least one exact lowercase viewer email address."
  }
}
variable "schedule_detail_viewers" {
  description = "Subset of viewers who may inspect assignments explicitly packaged by the application."
  type        = set(string)
  default     = []
  validation {
    condition     = length(setsubtract(var.schedule_detail_viewers, var.viewers)) == 0
    error_message = "Schedule detail access requires an existing viewer."
  }
}
variable "cookie_name" {
  type        = string
  description = "Unique ALB session cookie for this application."
  default     = "DispatchWebSession"
}
variable "listener" {
  description = "Existing HTTPS ALB and host rule priority. Null keeps the Web endpoint offline."
  type = object({
    arn               = string
    alb_arn           = string
    security_group_id = string
    dns_name          = string
    zone_id           = string
    priority          = number
  })
  default = null
}
variable "image_digest" {
  description = "ARM64 Web image in the module repository. Null creates foundations only."
  type        = string
  default     = null
  validation {
    condition     = var.image_digest == null || can(regex("^sha256:[0-9a-f]{64}$", var.image_digest))
    error_message = "Supply a full immutable sha256 digest."
  }
}
variable "installation" {
  description = "Cloud coordinator storeNamespace and display label for the shared reader. Omit only for a custom image with embedded settings."
  type        = object({ namespace = string, label = string })
  default     = null
  validation {
    condition     = var.installation == null ? true : (can(regex("^[a-zA-Z0-9-]+$", var.installation.namespace)) && trimspace(var.installation.label) != "")
    error_message = "Provide a non-empty label and a namespace of letters, digits and hyphens."
  }
}
