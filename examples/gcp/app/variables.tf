variable "parseable_username" {
  description = "Parseable administrator username."
  type        = string
}

variable "parseable_password" {
  description = "Parseable administrator password."
  type        = string
  sensitive   = true
}

variable "cluster_secret" {
  description = "Stable shared secret for distributed Parseable."
  type        = string
  sensitive   = true
}

variable "traefik_allowed_cidrs" {
  description = "Public IP ranges allowed to reach Parseable through Traefik. Use your public IP with /32."
  type        = list(string)

  validation {
    condition     = length(var.traefik_allowed_cidrs) > 0 && alltrue([for cidr in var.traefik_allowed_cidrs : can(cidrhost(cidr, 0))])
    error_message = "Set traefik_allowed_cidrs to at least one valid CIDR, such as 203.0.113.10/32."
  }
}

variable "parseable_env_revision" {
  description = "Set to 2 for the first Parseable credential change, then increase for each later change. Omit on first install."
  type        = number
  default     = null

  validation {
    condition     = var.parseable_env_revision == null ? true : var.parseable_env_revision >= 2 && floor(var.parseable_env_revision) == var.parseable_env_revision
    error_message = "parseable_env_revision must be an integer of 2 or greater when set."
  }
}
