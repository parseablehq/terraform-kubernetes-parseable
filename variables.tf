variable "release_name" {
  description = "Helm release name."
  type        = string
  default     = "parseable"
}

variable "namespace" {
  description = "Namespace where Parseable and its Secrets live."
  type        = string
  default     = "parseable"
}

variable "create_namespace" {
  description = "Create the namespace. Set false if it already exists and is managed elsewhere."
  type        = bool
  default     = true
}

variable "traefik" {
  description = "Install Traefik with one public LoadBalancer. Port 8000 serves Parseable; distributed mode also exposes ingestor on port 8001."
  type        = bool
  default     = false
}

variable "traefik_allowed_cidrs" {
  description = "Public IP ranges allowed to reach the Traefik LoadBalancer on both ports. Empty means unrestricted."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for cidr in var.traefik_allowed_cidrs : can(cidrhost(cidr, 0))])
    error_message = "traefik_allowed_cidrs must contain valid CIDR ranges, such as 203.0.113.10/32."
  }
}

variable "chart_version" {
  description = "Optional Parseable Helm chart version (3.2.8 or later). Omit to install the latest available chart."
  type        = string
  default     = null

  validation {
    condition     = var.chart_version == null || try(tonumber(split(".", var.chart_version)[0]) * 1000000 + tonumber(split(".", var.chart_version)[1]) * 1000 + tonumber(split(".", var.chart_version)[2]) >= 3002008, false)
    error_message = "chart_version must be 3.2.8 or later."
  }
}

variable "image" {
  description = "Set enterprise=true for Enterprise. Omit tag to use latest, image to use the matching repository, or pull_policy to use Always."
  type = object({
    enterprise  = optional(bool, false)
    image       = optional(string, "")
    tag         = optional(string, "latest")
    pull_policy = optional(string, "Always")
  })
  default  = {}
  nullable = false

  validation {
    condition = var.image.tag == "latest" || try(
      length(regexall("^v?[0-9]+\\.[0-9]+\\.[0-9]+$", var.image.tag)) == 1 &&
      (
        tonumber(split(".", trim(var.image.tag, "v"))[0]) > 3 ||
        (
          tonumber(split(".", trim(var.image.tag, "v"))[0]) == 3 &&
          (
            tonumber(split(".", trim(var.image.tag, "v"))[1]) > 2 ||
            (
              tonumber(split(".", trim(var.image.tag, "v"))[1]) == 2 &&
              tonumber(split(".", trim(var.image.tag, "v"))[2]) >= 8
            )
          )
        )
      ),
      false
    )
    error_message = "image.tag must be v3.2.8 or later, or latest."
  }
}

variable "deployment_mode" {
  description = "Parseable deployment mode: standalone or distributed."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["standalone", "distributed"], var.deployment_mode)
    error_message = "deployment_mode must be standalone or distributed."
  }
}

variable "store_type" {
  description = "Helm chart storage type."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["local-store", "s3-store", "gcs-store", "blob-store"], var.store_type)
    error_message = "store_type must be local-store, s3-store, gcs-store, or blob-store."
  }
}

variable "parseable_env" {
  description = "Required env Secret configuration. Set username, password, and other env keys to create a Secret (optional secretName), or set only secretName to use an existing Secret."
  type        = map(string)
  nullable    = false
  sensitive   = true

  validation {
    condition = nonsensitive(
      length([for key, value in var.parseable_env : key if key != "secretName" && value != null]) > 0 ?
      try(trimspace(var.parseable_env["username"]), "") != "" && try(trimspace(var.parseable_env["password"]), "") != "" :
      try(trimspace(var.parseable_env["secretName"]), "") != ""
    )
    error_message = "parseable_env needs username and password to create a Secret, or a non-empty secretName to use an existing Secret."
  }
}

variable "parseable_env_revision" {
  description = "Optional revision. If omitted, the managed Secret starts at revision 1. Set 2 for its first credential change, then increment for each change. For an existing Secret, update it yourself before incrementing to restart pods."
  type        = number
  default     = null

  validation {
    condition     = var.parseable_env_revision == null ? true : var.parseable_env_revision >= 2 && floor(var.parseable_env_revision) == var.parseable_env_revision
    error_message = "parseable_env_revision must be an integer of 2 or greater when set."
  }
}

variable "replica_count" {
  description = "Optional replica counts for distributed ingestor, querier, and prism nodes. Omitted nodes use chart defaults."
  type        = map(number)
  default     = {}

  validation {
    condition     = alltrue([for node in keys(var.replica_count) : contains(["ingestor", "querier", "prism"], node)])
    error_message = "replica_count keys must be ingestor, querier, or prism."
  }
}

variable "affinity" {
  description = "Optional Kubernetes pod affinity by node: standalone, ingestor, querier, or prism. Use the chart's affinity object for each node."
  type        = any
  default     = {}
  nullable    = false

  validation {
    condition = can(keys(var.affinity)) && alltrue([
      for node, config in var.affinity :
      contains(["standalone", "ingestor", "querier", "prism"], node) && can(keys(config))
    ])
    error_message = "affinity must be an object with standalone, ingestor, querier, or prism keys; each value must be an affinity object."
  }
}

variable "node_selectors" {
  description = "Optional Kubernetes nodeSelector labels by component: standalone, ingestor, querier, or prism."
  type        = map(map(string))
  default     = {}

  validation {
    condition     = alltrue([for node in keys(var.node_selectors) : contains(["standalone", "ingestor", "querier", "prism"], node)])
    error_message = "node_selectors keys must be standalone, ingestor, querier, or prism."
  }
}

variable "env" {
  description = "Environment variables by component: standalone, ingestor, querier, or prism."
  type        = map(map(string))
  default     = {}
}

variable "pod_annotations" {
  description = "Pod annotations by component. Module-managed Secret revision annotations are added automatically."
  type        = map(map(string))
  default     = {}
}

variable "pod_labels" {
  description = "Pod labels by component."
  type        = map(map(string))
  default     = {}
}

variable "priority_class_names" {
  description = "Existing Kubernetes PriorityClass name by component."
  type        = map(string)
  default     = {}
}

variable "tolerations" {
  description = "Kubernetes pod tolerations by component."
  type        = any
  default     = {}
  nullable    = false
}

variable "topology_spread_constraints" {
  description = "Kubernetes topology spread constraints by component."
  type        = any
  default     = {}
  nullable    = false
}

variable "termination_grace_period_seconds" {
  description = "Pod termination grace period in seconds by component."
  type        = map(number)
  default     = {}
}

variable "readiness_probes" {
  description = "Kubernetes readinessProbe settings by component."
  type        = any
  default     = {}
  nullable    = false
}

variable "init_containers" {
  description = "Readiness-wait init container settings for ingestor and querier."
  type        = any
  default     = {}
  nullable    = false
}

variable "service_ports" {
  description = "Kubernetes Service port by component."
  type        = map(number)
  default     = {}
}

variable "service_account" {
  description = "Optional Parseable Helm chart serviceAccount settings. Set annotations for cloud IAM roles, and use create=false with name for an existing ServiceAccount."
  type = object({
    create      = optional(bool, true)
    name        = optional(string, "parseable")
    annotations = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.service_account == null ? true : trimspace(var.service_account.name) != ""
    error_message = "service_account.name must not be empty."
  }
}

variable "resources" {
  description = "Optional CPU and memory requests/limits by node: standalone, ingestor, querier, or prism. Omitted nodes use chart defaults."
  type = map(object({
    requests = map(string)
    limits   = map(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for node in keys(var.resources) : contains(["standalone", "ingestor", "querier", "prism"], node)])
    error_message = "resources keys must be standalone, ingestor, querier, or prism."
  }
}

variable "persistence" {
  description = "Required chart persistence settings for the selected deployment mode: standalone (data, staging), or distributed ingestor (staging), querier (hotTier), and prism (persistence, cache). Use chart field names such as storageClass."
  type        = any
  nullable    = false

  validation {
    condition = length(keys(var.persistence)) > 0 && alltrue([
      for node in keys(var.persistence) :
      contains(var.deployment_mode == "standalone" ? ["standalone"] : ["ingestor", "querier", "prism"], node)
    ])
    error_message = "persistence must use standalone for standalone mode, or ingestor, querier, and prism for distributed mode."
  }
}

variable "service_types" {
  description = "Optional Kubernetes Service type by node: standalone, ingestor, querier, or prism. Omitted nodes use chart defaults."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for node, service_type in var.service_types : contains(["standalone", "ingestor", "querier", "prism"], node) && contains(["ClusterIP", "NodePort", "LoadBalancer"], service_type)])
    error_message = "service_types keys must be standalone, ingestor, querier, or prism; values must be ClusterIP, NodePort, or LoadBalancer."
  }
}

variable "name_override" {
  description = "Optional chart name override."
  type        = string
  default     = null
}

variable "fullname_override" {
  description = "Optional chart full name override."
  type        = string
  default     = null
}

variable "image_pull_secrets" {
  description = "Kubernetes imagePullSecrets references for OSS, for example [{ name = \"registry-secret\" }]."
  type        = list(object({ name = string }))
  default     = null
}

variable "enterprise_image_pull_secrets" {
  description = "Kubernetes imagePullSecrets references for Enterprise, for example [{ name = \"registry-secret\" }]."
  type        = list(object({ name = string }))
  default     = null
}

variable "gcs_credentials" {
  description = "Existing GCS credential Secret settings: secretName, secretKey, and mountPath."
  type        = any
  default     = null
}

variable "cluster_secret" {
  description = "Optional distributed cluster Secret override: enabled, secretName, and secretKey."
  type        = any
  default     = null
}

variable "security_context" {
  description = "Container securityContext shared by Parseable pods."
  type        = any
  default     = null
}

variable "pod_security_context" {
  description = "Pod securityContext for OSS pods."
  type        = any
  default     = null
}

variable "wait_image" {
  description = "Image settings for readiness-wait init containers."
  type        = any
  default     = null
}

variable "service_monitor" {
  description = "Optional metrics ServiceMonitor settings. Requires the ServiceMonitor CRD in the cluster."
  type        = any
  default     = null
}
