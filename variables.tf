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

variable "create_aws_infrastructure" {
  description = "Create EKS, S3, and IAM for Parseable. Leave false to use an existing Kubernetes cluster."
  type        = bool
  default     = false
}

variable "aws_config" {
  description = "AWS settings used only when create_aws_infrastructure is true. Configure the AWS provider's region in the calling configuration."
  type = object({
    name                         = optional(string, "parseable-eks")
    kubernetes_version           = optional(string, "1.36")
    vpc_cidr                     = optional(string, "10.44.0.0/16")
    availability_zone_count      = optional(number, 2)
    endpoint_public_access_cidrs = optional(list(string), ["0.0.0.0/0"])
    node = optional(object({
      instance_type = optional(string, "m7i.large")
      count         = optional(number, 2)
      disk_size     = optional(number, 50)
    }), {})
    s3_bucket_name = optional(string)
  })
  default  = {}
  nullable = false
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

  validation {
    condition = !var.create_aws_infrastructure || nonsensitive(
      try(trimspace(var.parseable_env["username"]), "") != "" &&
      try(trimspace(var.parseable_env["password"]), "") != ""
    )
    error_message = "create_aws_infrastructure requires username and password in parseable_env so Terraform can create the Secret in the new cluster."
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

variable "license" {
  description = "Optional Enterprise license. Set license to a local JSON file path to create a Secret; omit that field to use an existing Secret. Empty secretName and datakey use defaults. Omit the whole block, or leave all fields null, for the built-in trial."
  type = object({
    license    = optional(string)
    secretName = optional(string)
    datakey    = optional(string)
  })
  default = null
}

variable "license_revision" {
  description = "Increment after changing the local license JSON or existing license Secret to update its write-only Secret when managed here and rerun the chart's license Job."
  type        = number
  default     = 1
}

variable "extra_values" {
  description = "Additional Helm values YAML strings applied after the module's values. Do not put secret contents here."
  type        = list(string)
  default     = []
}
