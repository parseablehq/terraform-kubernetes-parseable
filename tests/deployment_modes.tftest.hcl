mock_provider "helm" {}
mock_provider "kubernetes" {}

run "standalone_oss" {
  command = plan

  variables {
    deployment_mode = "standalone"
    store_type      = "local-store"
    parseable_env = {
      username = "test-admin"
      password = "test-password"
    }
    persistence = {
      standalone = {
        data    = { enabled = true }
        staging = { enabled = true }
      }
    }
  }

  assert {
    condition     = can(local.helm_values.parseable.standalone) && !can(local.helm_values.parseable.distributed)
    error_message = "Standalone values must contain only the standalone component."
  }

  assert {
    condition     = local.helm_values.parseable.image.repository == "quay.io/parseablehq/parseable" && local.helm_values.parseable.image.tag == "latest" && !can(local.helm_values.parseable.enterprise)
    error_message = "Omitting image must use the OSS image and latest tag."
  }

  assert {
    condition     = length(helm_release.traefik) == 0
    error_message = "Traefik must be opt-in."
  }
}

run "standalone_enterprise" {
  command = plan

  variables {
    deployment_mode       = "standalone"
    store_type            = "local-store"
    image                 = { enterprise = true }
    traefik               = true
    traefik_allowed_cidrs = ["203.0.113.10/32"]
    parseable_env = {
      username = "test-admin"
      password = "test-password"
    }
    persistence = {
      standalone = {
        data    = { enabled = true }
        staging = { enabled = true }
      }
    }
  }

  assert {
    condition     = can(local.helm_values.parseable.standalone) && !can(local.helm_values.parseable.distributed) && local.helm_values.parseable.enterprise.image.repository == "quay.io/parseablehq/parseable-enterprise"
    error_message = "Enterprise standalone must use standalone values and the Enterprise image."
  }

  assert {
    condition = (
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ui.loadBalancer.servers[0].url == "http://parseable-standalone-service.parseable.svc.cluster.local:80" &&
      !can(yamldecode(helm_release.traefik[0].values[0]).ports.ingest)
    )
    error_message = "Standalone Traefik must expose only the standalone service."
  }

  assert {
    condition     = yamldecode(helm_release.traefik[0].values[0]).service.loadBalancerSourceRanges == ["203.0.113.10/32"]
    error_message = "Traefik must pass allowed CIDRs to the LoadBalancer Service."
  }
}

run "distributed_oss" {
  command = plan

  variables {
    deployment_mode = "distributed"
    store_type      = "s3-store"
    traefik         = true
    parseable_env = {
      username         = "test-admin"
      password         = "test-password"
      "cluster.secret" = "test-cluster-secret"
      "s3.url"         = "https://s3.example.test"
      "s3.bucket"      = "test-bucket"
      "s3.region"      = "test-region"
      "s3.access.key"  = "test-access-key"
      "s3.secret.key"  = "test-secret-key"
    }
    persistence = {
      ingestor = { staging = { enabled = true } }
      querier  = {}
    }
  }

  assert {
    condition     = can(local.helm_values.parseable.distributed.ingestor) && can(local.helm_values.parseable.distributed.querier) && !can(local.helm_values.parseable.distributed.prism) && !can(local.helm_values.parseable.enterprise) && !can(local.helm_values.parseable.standalone)
    error_message = "OSS distributed must contain only ingestor and querier."
  }

  assert {
    condition     = yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ui.loadBalancer.servers[0].url == "http://parseable-querier-service.parseable.svc.cluster.local:80"
    error_message = "OSS distributed Traefik must route the UI to querier."
  }
}

run "distributed_enterprise" {
  command = plan

  variables {
    deployment_mode = "distributed"
    store_type      = "s3-store"
    image           = { enterprise = true }
    traefik         = true
    node_selectors = {
      ingestor = { role = "ingestor" }
      querier  = { role = "query" }
      prism    = { role = "query" }
    }
    service_account = {
      annotations = { "eks.amazonaws.com/role-arn" = "arn:aws:iam::123456789012:role/parseable-s3" }
    }
    pod_labels           = { ingestor = { team = "observability" } }
    env                  = { ingestor = { RUST_LOG = "info" } }
    service_monitor      = { enabled = false }
    service_ports        = { prism = 8080 }
    priority_class_names = { ingestor = "high-priority" }
    tolerations = {
      ingestor = [{ key = "role", operator = "Equal", value = "ingestor", effect = "NoSchedule" }]
    }
    wait_image = { repository = "docker.io/curlimages/curl", tag = "8.23.0", pullPolicy = "IfNotPresent" }
    parseable_env = {
      username         = "test-admin"
      password         = "test-password"
      "cluster.secret" = "test-cluster-secret"
      "s3.url"         = "https://s3.example.test"
      "s3.bucket"      = "test-bucket"
      "s3.region"      = "test-region"
      "s3.access.key"  = "test-access-key"
      "s3.secret.key"  = "test-secret-key"
    }
    persistence = {
      ingestor = { staging = { enabled = true } }
      querier  = { hotTier = { enabled = true } }
      prism    = { cache = { enabled = true } }
    }
  }

  assert {
    condition     = can(local.helm_values.parseable.distributed.ingestor) && can(local.helm_values.parseable.distributed.querier) && can(local.helm_values.parseable.distributed.prism) && !can(local.helm_values.parseable.standalone)
    error_message = "Enterprise distributed values must include ingestor, querier, and prism only."
  }

  assert {
    condition     = local.helm_values.parseable.enterprise.image.repository == "quay.io/parseablehq/parseable-enterprise" && local.helm_values.parseable.enterprise.image.tag == "latest"
    error_message = "Enterprise must use the Enterprise image and latest tag by default."
  }

  assert {
    condition = (
      local.helm_values.parseable.distributed.ingestor.nodeSelector.role == "ingestor" &&
      local.helm_values.parseable.distributed.querier.nodeSelector.role == "query" &&
      local.helm_values.parseable.distributed.prism.nodeSelector.role == "query" &&
      local.helm_values.parseable.serviceAccount.annotations["eks.amazonaws.com/role-arn"] == "arn:aws:iam::123456789012:role/parseable-s3"
    )
    error_message = "Node selectors and ServiceAccount annotations must reach the chart values."
  }

  assert {
    condition = (
      local.helm_values.parseable.distributed.ingestor.podLabels.team == "observability" &&
      local.helm_values.parseable.distributed.ingestor.env.RUST_LOG == "info" &&
      local.helm_values.parseable.distributed.ingestor.priorityClassName == "high-priority" &&
      local.helm_values.parseable.distributed.ingestor.tolerations[0].key == "role" &&
      local.helm_values.parseable.distributed.prism.service.port == 8080 &&
      local.helm_values.parseable.waitImage.repository == "docker.io/curlimages/curl" &&
      local.helm_values.parseable.metrics.serviceMonitor.enabled == false &&
      length(helm_release.parseable.values) == 1
    )
    error_message = "Named inputs must reach one Helm values document."
  }

  assert {
    condition = (
      length(helm_release.traefik) == 1 &&
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ui.loadBalancer.servers[0].url == "http://parseable-prism-service.parseable.svc.cluster.local:8080" &&
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ingestor.loadBalancer.servers[0].url == "http://parseable-ingestor-service.parseable.svc.cluster.local:80"
    )
    error_message = "Traefik must send port 8000 to Prism and port 8001 to ingestor."
  }

  assert {
    condition     = output.http_endpoint == "http://parseable-prism-service.parseable.svc.cluster.local:8080" && output.port_forward_command == "kubectl port-forward -n parseable svc/parseable-prism-service 8000:8080"
    error_message = "Connection outputs must use the configured Prism Service port."
  }
}

run "custom_name_override" {
  command = plan

  variables {
    deployment_mode = "standalone"
    store_type      = "local-store"
    traefik         = true
    name_override   = "custom"
    service_ports   = { standalone = 8080 }
    parseable_env = {
      username = "test-admin"
      password = "test-password"
    }
    persistence = {
      standalone = {
        data    = { enabled = true }
        staging = { enabled = true }
      }
    }
  }

  assert {
    condition = (
      local.chart_fullname == "parseable-custom" &&
      output.http_endpoint == "http://parseable-custom-standalone-service.parseable.svc.cluster.local:8080" &&
      output.port_forward_command == "kubectl port-forward -n parseable svc/parseable-custom-standalone-service 8000:8080" &&
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ui.loadBalancer.servers[0].url == "http://parseable-custom-standalone-service.parseable.svc.cluster.local:8080"
    )
    error_message = "Name override and Service port must match the chart, outputs, and Traefik."
  }
}

run "custom_fullname_and_cluster_key" {
  command = plan

  variables {
    deployment_mode   = "distributed"
    store_type        = "s3-store"
    image             = { enterprise = true }
    traefik           = true
    name_override     = "ignored"
    fullname_override = "custom-fullname"
    service_ports     = { prism = 8080, ingestor = 8081 }
    cluster_secret = {
      enabled    = true
      secretName = "parseable-env-secret"
      secretKey  = "custom.cluster.key"
    }
    parseable_env = {
      username             = "test-admin"
      password             = "test-password"
      "custom.cluster.key" = "test-cluster-secret"
    }
    persistence = {
      ingestor = { staging = { enabled = true } }
      querier  = { hotTier = { enabled = true } }
      prism    = { cache = { enabled = true } }
    }
  }

  assert {
    condition = (
      local.chart_fullname == "custom-fullname" &&
      output.http_endpoint == "http://custom-fullname-prism-service.parseable.svc.cluster.local:8080" &&
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ui.loadBalancer.servers[0].url == "http://custom-fullname-prism-service.parseable.svc.cluster.local:8080" &&
      yamldecode(yamldecode(helm_release.traefik[0].values[0]).providers.file.content).http.services.ingestor.loadBalancer.servers[0].url == "http://custom-fullname-ingestor-service.parseable.svc.cluster.local:8081"
    )
    error_message = "Fullname override and custom cluster Secret key must work together."
  }
}
