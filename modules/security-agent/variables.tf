variable "name" {
  description = "Short prefix for IAM policy names and descriptions (e.g. client or stack name)."
  type        = string
}

variable "worker_role_name" {
  description = "Optional existing ECS worker task IAM role name to attach read-only AWS Inspector, ECR, ECS discovery, and cross-account assume-role permissions."
  type        = string
  default     = null
}

variable "coordinator_execution_role_name" {
  description = "Optional existing ECS coordinator execution IAM role name to grant secretsmanager:GetSecretValue on the Neo Slack secret."
  type        = string
  default     = null
}

variable "enable_local_inspector" {
  description = "Grant read-only AWS Inspector v2, ECR scan read, and ECS task-discovery permissions on the worker role."
  type        = bool
  default     = true
}

variable "cross_account_inspector_role_arns" {
  description = "Optional list of cross-account read-only Inspector IAM role ARNs the worker may assume via sts:AssumeRole."
  type        = list(string)
  default     = []
}

variable "create_neo_slack_secret" {
  description = "Create a Secrets Manager container for Neo's dedicated Slack Socket Mode botToken/appToken JSON."
  type        = bool
  default     = true
}

variable "neo_slack_secret_name" {
  description = "Secrets Manager secret name for Neo's Slack credentials."
  type        = string
  default     = "dispatch/neo-slack"
}

variable "secret_recovery_window_in_days" {
  description = "Recovery window for the Neo Slack secret container."
  type        = number
  default     = 7
}

variable "ecr_repository_names" {
  description = "List of ECR repository names to attach standardized untagged-expiry and image-retention lifecycle policies (keeps AWS Inspector focused on recent builds)."
  type        = list(string)
  default     = []
}

variable "ecr_untagged_expire_days" {
  description = "Expire untagged ECR images after this many days."
  type        = number
  default     = 3
}

variable "ecr_max_image_count" {
  description = "Maximum number of images to retain per ECR repository."
  type        = number
  default     = 5
}

variable "security_merge_mode" {
  description = "Dependabot auto-merge mode exported in coordinator_environment (auto-merge-patch-minor, auto-merge-security, dry-run, off)."
  type        = string
  default     = "auto-merge-patch-minor"

  validation {
    condition     = contains(["auto-merge-patch-minor", "auto-merge-security", "dry-run", "off"], var.security_merge_mode)
    error_message = "security_merge_mode must be one of: auto-merge-patch-minor, auto-merge-security, dry-run, off."
  }
}

variable "security_slack_channel_id" {
  description = "Default allowlisted Slack channel ID for Neo's daily security digest."
  type        = string
}

variable "security_schedules_enabled" {
  description = "Enable Neo's daily schedule inside the Dispatch Cloud Coordinator."
  type        = bool
  default     = true
}

variable "neo_active_channels" {
  description = "Comma-separated channel IDs/slugs or '*' for Neo's dedicated Slack app."
  type        = string
  default     = "*"
}

variable "tags" {
  description = "Tags applied to created AWS resources."
  type        = map(string)
  default     = {}
}
