mock_provider "aws" {}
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
}

run "standalone_enterprise" {
  command = plan

  variables {
    deployment_mode = "standalone"
    store_type      = "local-store"
    image           = { enterprise = true }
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
}

run "distributed_oss" {
  command = plan

  variables {
    deployment_mode = "distributed"
    store_type      = "s3-store"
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
}

run "distributed_enterprise" {
  command = plan

  variables {
    deployment_mode = "distributed"
    store_type      = "s3-store"
    image           = { enterprise = true }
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
}
