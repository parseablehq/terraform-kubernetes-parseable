locals {
  enterprise = var.image.enterprise
  env_secret_data = merge(
    { for key, value in var.parseable_env : key => value if key != "secretName" && value != null },
    var.create_aws_infrastructure ? {
      "s3.url"    = "https://s3.${module.aws_infrastructure[0].aws_region}.amazonaws.com"
      "s3.region" = module.aws_infrastructure[0].aws_region
      "s3.bucket" = module.aws_infrastructure[0].s3_bucket_name
    } : {}
  )
  env_secret_name  = nonsensitive(try(trimspace(var.parseable_env["secretName"]), "") == "" ? "parseable-env-secret" : var.parseable_env["secretName"])
  license_enabled  = var.license == null ? false : var.license.license != null || var.license.secretName != null || var.license.datakey != null
  license_name     = local.license_enabled ? try(trimspace(var.license.secretName), "") == "" ? "parseable-license" : var.license.secretName : null
  license_data_key = local.license_enabled ? try(trimspace(var.license.datakey), "") == "" ? "parseable_license.json" : var.license.datakey : null
  license_path     = var.license == null ? null : var.license.license == null ? null : trimspace(var.license.license) == "" ? null : var.license.license
  pod_annotations = merge(
    var.parseable_env_revision != null ? {
      "terraform.parseable.com/env-secret-revision" = tostring(var.parseable_env_revision)
    } : {},
    local.license_enabled ? {
      "terraform.parseable.com/license-revision" = tostring(var.license_revision)
    } : {}
  )
  image_values = merge(
    {
      repository = var.image.image != "" ? var.image.image : (local.enterprise ? "quay.io/parseablehq/parseable-enterprise" : "quay.io/parseablehq/parseable")
    },
    { tag = var.image.tag },
    { pullPolicy = var.image.pull_policy != "" ? var.image.pull_policy : "Always" }
  )

  # Only Secret names and revision counters enter Helm values. Secret contents
  # are sent to Kubernetes through write-only provider attributes in secret.tf.
  helm_values = {
    parseable = merge(
      {
        deploymentMode = var.deployment_mode
        store = {
          type       = var.store_type
          secretName = local.env_secret_name
        }
      },
      local.enterprise ? {
        enterprise = merge(
          { enabled = true, image = local.image_values },
          local.license_enabled ? {
            license = {
              secretName = local.license_name
              dataKey    = local.license_data_key
            }
          } : {}
        )
      } : {},
      {
        for mode, config in {
          standalone = {
            unified = merge(
              length(local.pod_annotations) > 0 ? { podAnnotations = local.pod_annotations } : {},
              contains(keys(var.affinity), "standalone") ? { affinity = var.affinity["standalone"] } : {},
              contains(keys(var.resources), "standalone") ? { resources = var.resources["standalone"] } : {},
              contains(keys(var.service_types), "standalone") ? { service = { type = var.service_types["standalone"] } } : {},
              contains(keys(var.persistence), "standalone") ? { persistence = var.persistence["standalone"] } : {}
            )
          }
          distributed = merge({
            ingestor = merge(
              length(local.pod_annotations) > 0 ? { podAnnotations = local.pod_annotations } : {},
              contains(keys(var.affinity), "ingestor") ? { affinity = var.affinity["ingestor"] } : {},
              contains(keys(var.replica_count), "ingestor") ? { replicas = var.replica_count["ingestor"] } : {},
              contains(keys(var.resources), "ingestor") ? { resources = var.resources["ingestor"] } : {},
              contains(keys(var.service_types), "ingestor") ? { service = { type = var.service_types["ingestor"] } } : {},
              contains(keys(var.persistence), "ingestor") ? { persistence = var.persistence["ingestor"] } : {}
            )
            querier = merge(
              length(local.pod_annotations) > 0 ? { podAnnotations = local.pod_annotations } : {},
              contains(keys(var.affinity), "querier") ? { affinity = var.affinity["querier"] } : {},
              contains(keys(var.replica_count), "querier") ? { replicas = var.replica_count["querier"] } : {},
              contains(keys(var.resources), "querier") ? { resources = var.resources["querier"] } : {},
              contains(keys(var.service_types), "querier") ? { service = { type = var.service_types["querier"] } } : {},
              contains(keys(var.persistence), "querier") ? { persistence = var.persistence["querier"] } : {}
            )
            }, local.enterprise ? {
            prism = merge(
              length(local.pod_annotations) > 0 ? { podAnnotations = local.pod_annotations } : {},
              contains(keys(var.affinity), "prism") ? { affinity = var.affinity["prism"] } : {},
              contains(keys(var.replica_count), "prism") ? { replicas = var.replica_count["prism"] } : {},
              contains(keys(var.resources), "prism") ? { resources = var.resources["prism"] } : {},
              contains(keys(var.service_types), "prism") ? { service = { type = var.service_types["prism"] } } : {},
              try(var.persistence["prism"], {})
            )
          } : {})
        } : mode => config if mode == var.deployment_mode
      },
      !local.enterprise ? {
        image = local.image_values
      } : {},
      var.deployment_mode == "distributed" ? {
        clusterSecret = {
          enabled    = true
          secretName = local.env_secret_name
          secretKey  = "cluster.secret"
        }
      } : {}
    )
  }
}

module "aws_infrastructure" {
  count  = var.create_aws_infrastructure ? 1 : 0
  source = "./modules/aws-eks"

  name                         = var.aws_config.name
  kubernetes_version           = var.aws_config.kubernetes_version
  vpc_cidr                     = var.aws_config.vpc_cidr
  availability_zone_count      = var.aws_config.availability_zone_count
  endpoint_public_access_cidrs = var.aws_config.endpoint_public_access_cidrs
  node                         = var.aws_config.node
  s3_bucket_name               = var.aws_config.s3_bucket_name
  namespace                    = var.namespace
  service_account_name         = var.release_name
}

resource "kubernetes_storage_class_v1" "gp3" {
  count = var.create_aws_infrastructure ? 1 : 0

  metadata {
    name = "parseable-gp3"
  }
  storage_provisioner    = "ebs.csi.aws.com"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true
  parameters = {
    type      = "gp3"
    encrypted = "true"
  }

  depends_on = [module.aws_infrastructure]
}

resource "kubernetes_namespace_v1" "parseable" {
  count = var.create_namespace ? 1 : 0

  metadata {
    name = var.namespace
  }

  depends_on = [module.aws_infrastructure]
}

resource "helm_release" "parseable" {
  name       = var.release_name
  repository = "https://charts.parseable.com"
  chart      = "parseable"
  version    = var.chart_version
  namespace  = var.namespace
  values = concat(
    [yamlencode(local.helm_values)],
    var.create_aws_infrastructure ? [yamlencode({
      parseable = {
        serviceAccount = {
          create = true
          name   = var.release_name
          annotations = {
            "eks.amazonaws.com/role-arn" = module.aws_infrastructure[0].parseable_role_arn
          }
        }
      }
    })] : [],
    var.extra_values
  )
  wait          = true
  wait_for_jobs = true
  timeout       = 900

  depends_on = [
    kubernetes_namespace_v1.parseable,
    kubernetes_secret_v1.env,
    kubernetes_secret_v1.license,
    kubernetes_storage_class_v1.gp3,
  ]

  lifecycle {
    precondition {
      condition     = var.deployment_mode != "distributed" || var.store_type != "local-store"
      error_message = "Distributed Parseable requires an object store."
    }

    precondition {
      condition = (
        var.deployment_mode != "distributed" ||
        !nonsensitive(length(local.env_secret_data) > 0) ||
        nonsensitive(try(trimspace(var.parseable_env["cluster.secret"]), "") != "")
      )
      error_message = "Distributed Parseable needs a non-empty cluster.secret in parseable_env when this module creates the env Secret."
    }

    precondition {
      condition = (
        var.deployment_mode != "standalone" || var.store_type != "local-store" ||
        !try(var.persistence.standalone.staging.enabled == true, true) ||
        try(var.persistence.standalone.data.enabled == true, true)
      )
      error_message = "Standalone local-store requires persistence.data.enabled=true when persistence.staging.enabled=true; disable staging persistence or enable data persistence."
    }

    precondition {
      condition     = !local.license_enabled || local.enterprise
      error_message = "license requires image.enterprise = true."
    }

    precondition {
      condition     = local.enterprise || !can(var.persistence.querier.hotTier)
      error_message = "persistence.querier.hotTier requires image.enterprise = true; remove hotTier for OSS."
    }

    precondition {
      condition = local.enterprise || (
        !contains(keys(var.replica_count), "prism") &&
        !contains(keys(var.affinity), "prism") &&
        !contains(keys(var.resources), "prism") &&
        !contains(keys(var.service_types), "prism") &&
        !can(var.persistence.prism)
      )
      error_message = "Prism settings require image.enterprise = true; remove prism from replica_count, affinity, resources, service_types, and persistence for OSS."
    }
  }
}
