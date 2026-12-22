locals {
  enterprise         = var.image.enterprise
  env_secret_data    = { for key, value in var.parseable_env : key => value if key != "secretName" && value != null }
  env_secret_name    = nonsensitive(try(trimspace(var.parseable_env["secretName"]), "") == "" ? "parseable-env-secret" : var.parseable_env["secretName"])
  cluster_secret_key = var.cluster_secret != null && try(var.cluster_secret.enabled == true, false) ? coalesce(try(var.cluster_secret.secretKey, null), "cluster.secret") : "cluster.secret"
  pod_annotations = var.parseable_env_revision != null ? {
    "terraform.parseable.com/env-secret-revision" = tostring(var.parseable_env_revision)
  } : {}
  image_values = merge(
    {
      repository = var.image.image != "" ? var.image.image : (local.enterprise ? "quay.io/parseablehq/parseable-enterprise" : "quay.io/parseablehq/parseable")
    },
    { tag = var.image.tag },
    { pullPolicy = var.image.pull_policy != "" ? var.image.pull_policy : "Always" }
  )
  components = ["standalone", "ingestor", "querier", "prism"]
  configured_nodes = distinct(concat(
    keys(var.affinity), keys(var.node_selectors), keys(var.env), keys(var.pod_annotations),
    keys(var.pod_labels), keys(var.priority_class_names), keys(var.tolerations),
    keys(var.topology_spread_constraints), keys(var.termination_grace_period_seconds),
    keys(var.readiness_probes), keys(var.init_containers), keys(var.service_ports),
    keys(var.replica_count), keys(var.resources), keys(var.service_types), keys(var.persistence)
  ))
  node_options = {
    for component in local.components : component => merge(
      length(merge(lookup(var.pod_annotations, component, {}), local.pod_annotations)) > 0 ? {
        podAnnotations = merge(lookup(var.pod_annotations, component, {}), local.pod_annotations)
      } : {},
      contains(keys(var.env), component) ? { env = var.env[component] } : {},
      contains(keys(var.pod_labels), component) ? { podLabels = var.pod_labels[component] } : {},
      contains(keys(var.affinity), component) ? { affinity = var.affinity[component] } : {},
      contains(keys(var.node_selectors), component) ? { nodeSelector = var.node_selectors[component] } : {},
      contains(keys(var.tolerations), component) ? { tolerations = var.tolerations[component] } : {},
      contains(keys(var.topology_spread_constraints), component) ? { topologySpreadConstraints = var.topology_spread_constraints[component] } : {},
      contains(keys(var.priority_class_names), component) ? { priorityClassName = var.priority_class_names[component] } : {},
      contains(keys(var.termination_grace_period_seconds), component) ? { terminationGracePeriodSeconds = var.termination_grace_period_seconds[component] } : {},
      contains(keys(var.readiness_probes), component) ? { readinessProbe = var.readiness_probes[component] } : {},
      contains(keys(var.init_containers), component) ? { initContainer = var.init_containers[component] } : {},
      contains(keys(var.replica_count), component) ? { replicas = var.replica_count[component] } : {},
      contains(keys(var.resources), component) ? { resources = var.resources[component] } : {},
      contains(keys(var.service_types), component) || contains(keys(var.service_ports), component) ? {
        service = merge(
          contains(keys(var.service_types), component) ? { type = var.service_types[component] } : {},
          contains(keys(var.service_ports), component) ? { port = var.service_ports[component] } : {}
        )
      } : {},
      component != "prism" && contains(keys(var.persistence), component) ? { persistence = var.persistence[component] } : {}
    )
  }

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
      { for name, config in {
        nameOverride       = var.name_override
        fullnameOverride   = var.fullname_override
        imagePullSecrets   = var.image_pull_secrets
        serviceAccount     = var.service_account
        securityContext    = var.security_context
        podSecurityContext = var.pod_security_context
        waitImage          = var.wait_image
      } : name => config if config != null },
      var.service_monitor != null ? { metrics = { serviceMonitor = var.service_monitor } } : {},
      var.gcs_credentials != null ? { store = merge({ type = var.store_type, secretName = local.env_secret_name }, { gcsCredentials = var.gcs_credentials }) } : {},
      local.enterprise ? {
        enterprise = merge(
          { enabled = true, image = local.image_values },
          var.enterprise_image_pull_secrets != null ? { imagePullSecrets = var.enterprise_image_pull_secrets } : {}
        )
      } : {},
      {
        for mode, config in {
          standalone = { unified = local.node_options.standalone }
          distributed = merge({
            ingestor = local.node_options.ingestor
            querier  = local.node_options.querier
          }, local.enterprise ? { prism = merge(local.node_options.prism, try(var.persistence.prism, {})) } : {})
        } : mode => config if mode == var.deployment_mode
      },
      !local.enterprise ? {
        image = local.image_values
      } : {},
      var.deployment_mode == "distributed" ? {
        clusterSecret = var.cluster_secret != null ? var.cluster_secret : {
          enabled    = true
          secretName = local.env_secret_name
          secretKey  = "cluster.secret"
        }
      } : {}
    )
  }

  traefik_ui_service       = "http://${local.service_name}.${var.namespace}.svc.cluster.local:${local.service_port}"
  traefik_ingestor_service = "http://${local.chart_fullname}-ingestor-service.${var.namespace}.svc.cluster.local:${lookup(var.service_ports, "ingestor", 80)}"
  traefik_http_routers = merge(
    { ui = { entryPoints = ["web"], rule = "PathPrefix(`/`)", service = "ui" } },
    var.deployment_mode == "distributed" ? {
      ingestor = { entryPoints = ["ingest"], rule = "PathPrefix(`/`)", service = "ingestor" }
    } : {}
  )
  traefik_http_services = merge(
    { ui = { loadBalancer = { servers = [{ url = local.traefik_ui_service }] } } },
    var.deployment_mode == "distributed" ? {
      ingestor = { loadBalancer = { servers = [{ url = local.traefik_ingestor_service }] } }
    } : {}
  )
  traefik_ports = merge(
    {
      web       = { exposedPort = 8000 }
      websecure = { expose = { default = false } }
    },
    var.deployment_mode == "distributed" ? {
      ingest = { port = 8001, exposedPort = 8001, expose = { default = true } }
    } : {}
  )
}

resource "kubernetes_namespace_v1" "parseable" {
  count = var.create_namespace ? 1 : 0

  metadata {
    name = var.namespace
  }
}

resource "helm_release" "parseable" {
  name          = var.release_name
  repository    = "https://charts.parseable.com"
  chart         = "parseable"
  version       = var.chart_version
  namespace     = var.namespace
  values        = [yamlencode(local.helm_values)]
  wait          = true
  wait_for_jobs = true
  timeout       = 900

  depends_on = [
    kubernetes_namespace_v1.parseable,
    kubernetes_secret_v1.env,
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
        (var.cluster_secret != null && try(var.cluster_secret.enabled == true, false) && try(var.cluster_secret.secretName != local.env_secret_name, false)) ||
        nonsensitive(try(trimspace(var.parseable_env[local.cluster_secret_key]), "") != "")
      )
      error_message = "Distributed Parseable needs a non-empty ${local.cluster_secret_key} in parseable_env when this module creates the env Secret."
    }

    precondition {
      condition = alltrue([
        for node in local.configured_nodes : contains(
          var.deployment_mode == "standalone" ? ["standalone"] : local.enterprise ? ["ingestor", "querier", "prism"] : ["ingestor", "querier"],
          node
        )
      ])
      error_message = "Component settings must match deployment_mode and edition: standalone; distributed OSS ingestor/querier; or distributed Enterprise ingestor/querier/prism."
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
      condition     = var.gcs_credentials == null || var.store_type == "gcs-store"
      error_message = "gcs_credentials requires store_type = gcs-store."
    }

    precondition {
      condition     = var.cluster_secret == null || var.deployment_mode == "distributed"
      error_message = "cluster_secret applies only to distributed mode."
    }

    precondition {
      condition     = local.enterprise || var.enterprise_image_pull_secrets == null
      error_message = "enterprise_image_pull_secrets requires image.enterprise = true."
    }

    precondition {
      condition     = alltrue([for node in keys(var.init_containers) : contains(["ingestor", "querier"], node)])
      error_message = "init_containers only supports ingestor and querier."
    }

    precondition {
      condition     = local.enterprise || !can(var.persistence.querier.hotTier)
      error_message = "persistence.querier.hotTier requires image.enterprise = true; remove hotTier for OSS."
    }

    precondition {
      condition = local.enterprise || (
        !contains(keys(var.replica_count), "prism") &&
        !contains(keys(var.affinity), "prism") &&
        !contains(keys(var.node_selectors), "prism") &&
        !contains(keys(var.resources), "prism") &&
        !contains(keys(var.service_types), "prism") &&
        !can(var.persistence.prism)
      )
      error_message = "Prism settings require image.enterprise = true; remove prism from replica_count, affinity, node_selectors, resources, service_types, and persistence for OSS."
    }
  }
}

resource "helm_release" "traefik" {
  count      = var.traefik ? 1 : 0
  name       = "${var.release_name}-traefik"
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  version    = "37.3.0"
  namespace  = var.namespace
  wait       = true
  timeout    = 900
  skip_crds  = true

  values = [yamlencode({
    ingressClass = { enabled = false }
    gateway      = { enabled = false }
    gatewayClass = { enabled = false }
    rbac         = { enabled = false }
    providers = {
      kubernetesCRD     = { enabled = false }
      kubernetesIngress = { enabled = false }
      kubernetesGateway = { enabled = false }
      file = {
        enabled = true
        content = yamlencode({
          http = {
            routers  = local.traefik_http_routers
            services = local.traefik_http_services
          }
        })
      }
    }
    ports = local.traefik_ports
    service = {
      type                     = "LoadBalancer"
      loadBalancerSourceRanges = var.traefik_allowed_cidrs
    }
  })]

  depends_on = [helm_release.parseable]
}

data "kubernetes_service_v1" "traefik" {
  count = var.traefik ? 1 : 0

  metadata {
    name      = helm_release.traefik[0].name
    namespace = var.namespace
  }

  depends_on = [helm_release.traefik]
}
