variable "application" {
  description = "New central-service contract; only secret references. No legacy Web accounts or launcher configuration. The image contains consumer definitions and an authorization module."
  type = object({
    origin                  = string
    database_url_secret_arn = string
    database_ca_pem         = string
    central_config          = any
    auth_module             = string
    auth_secret_arns        = optional(map(string), {})
    worker_config           = any
    worker_token_secret_arn = string
  })
  default = null
  validation {
    condition = var.application == null ? true : (
      can(regex("^https://[A-Za-z0-9.-]+(:[0-9]+)?$", var.application.origin)) &&
      startswith(var.application.auth_module, "/") &&
      strcontains(var.application.database_ca_pem, "BEGIN CERTIFICATE") &&
      !strcontains(var.application.database_ca_pem, "PRIVATE KEY")
    )
    error_message = "Supply HTTPS origin, absolute trusted authorization module and public database CA PEM. Secret values must be provisioned outside Terraform."
  }
}
