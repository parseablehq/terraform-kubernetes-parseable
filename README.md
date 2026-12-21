# Terraform Kubernetes - Parseable

Terraform module for deploying Parseable on Kubernetes with the official Helm chart. The module can use an existing cluster or create EKS, S3, and IAM.

**Helm chart:** [Parseable Helm chart](https://github.com/parseablehq/helm-charts/tree/main/charts/parseable)

The Registry examples below target the planned `0.1.0` module release. The examples in this repository use `source = "../.."` for local testing.

## Kubernetes prerequisites

- Terraform 1.11 or later. For an existing cluster, you need a kubeconfig context with permissions to install Parseable. 
- For an existing cluster, a StorageClass for persistent volumes. Check available names with `kubectl get storageclass`. The EKS example creates its own.

## Examples

| Example | Deployment |
| --- | --- |
| [`examples/standalone`](examples/standalone/) | One Enterprise pod with local storage. Remove the `image` block for OSS. |
| [`examples/distributed`](examples/distributed/) | Enterprise ingestor, querier, and Prism with S3-compatible storage. Starts with one pod per component; see the HA note below. Remove Enterprise and Prism settings for OSS. |
| [`examples/aws-eks`](examples/aws-eks/) | One EKS cluster and a distributed Enterprise Parseable install. |

## Kubernetes standalone example (Single Node)

One pod runs the UI, ingestion, and queries. `local-store` keeps data on the pod's persistent volumes. Use this for a small installation or evaluation; the single pod is a single point of failure.

The complete module call below is from [`examples/standalone/main.tf`](examples/standalone/main.tf). It selects Enterprise. For OSS, delete only the `image` block; the module then uses the OSS image. The repository example uses `source = "../.."` for local testing. The block below uses the Registry source for use after publication.

```hcl
module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  # Helm release and Kubernetes namespace
  namespace     = "parseable"
  release_name  = "parseable"
  chart_version = "3.2.8"

  # Single pod with local storage
  deployment_mode = "standalone"
  store_type      = "local-store"

  # Enterprise image; omit this block to use the OSS image
  image = {
    enterprise = true
    image      = "quay.io/parseablehq/parseable-enterprise"
    tag        = "latest"
  }

  # Admin credentials; use secretName here to reference an existing Secret
  parseable_env = {
    username = var.parseable_username
    password = var.parseable_password
  }

  # CPU and memory for the Parseable pod
  resources = {
    standalone = {
      requests = { cpu = "250m", memory = "250Mi" }
      limits   = { cpu = "500m", memory = "1Gi" }
    }
  }

  # Data and staging volumes; set the StorageClass in terraform.tfvars
  persistence = {
    standalone = {
      data = {
        enabled      = true
        storageClass = var.storage_class
        size         = "10Gi"
      }
      staging = {
        enabled      = true
        storageClass = var.storage_class
        size         = "10Gi"
      }
    }
  }

  # Optional: put other chart settings in values.yaml beside this file
  # extra_values = [file("${path.module}/values.yaml")]
}
```

The example's [`versions.tf`](examples/standalone/versions.tf) configures the Helm and Kubernetes providers, and [`variables.tf`](examples/standalone/variables.tf) declares the inputs used above. From the repository root:

```bash
cp examples/standalone/terraform.tfvars.example examples/standalone/terraform.tfvars
```

Set these values in `examples/standalone/terraform.tfvars`:

```hcl
parseable_username = "admin"
parseable_password = "REPLACE_WITH_A_STRONG_PASSWORD"
storage_class      = "REPLACE_WITH_YOUR_STORAGE_CLASS"

# kube_context = "my-cluster" # Optional; otherwise uses the current context.
```

Then run:

```bash
terraform -chdir=examples/standalone init
terraform -chdir=examples/standalone plan
terraform -chdir=examples/standalone apply
```

Run the printed port-forward command and open `http://localhost:8000`.

## Kubernetes distributed example (High Availability)

Ingestor and querier run as separate pods and share an S3-compatible object store. Enterprise adds Prism for cluster coordination and the UI. You need an existing bucket and a Kubernetes StorageClass.

**HA sizing:** This runnable example starts with one ingestor, one querier, and one Prism. It demonstrates distributed mode but does not provide high availability with one replica each. For Enterprise HA, increase `replica_count`, provide enough worker nodes, and spread the pods across nodes. OSS supports a single querier, so adding ingestor replicas alone does not make the whole service highly available.

The complete Enterprise module call below is from [`examples/distributed/main.tf`](examples/distributed/main.tf). The repository file uses the local module source; this block uses the Registry source for use after publication.

```hcl
module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  # Helm release and Kubernetes namespace
  namespace     = "parseable"
  release_name  = "parseable"
  chart_version = "3.2.8"

  # S3-compatible object store
  deployment_mode = "distributed"
  store_type      = "s3-store"

  # Enterprise image; omit this block to use the OSS image
  image = {
    enterprise = true
    image      = "quay.io/parseablehq/parseable-enterprise"
    tag        = "latest"
  }

  # Admin, cluster secret, and object store credentials
  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "s3.url"         = var.s3_url
    "s3.access.key"  = var.s3_access_key
    "s3.secret.key"  = var.s3_secret_key
    "s3.region"      = var.s3_region
    "s3.bucket"      = var.s3_bucket
  }

  # Number of pods per component
  replica_count = {
    ingestor = 1
    querier  = 1
    prism    = 1
  }

  # CPU and memory for each pod
  resources = {
    ingestor = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
    querier = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
    prism = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
  }

  # Kubernetes Service type for each component
  service_types = {
    ingestor = "ClusterIP"
    querier  = "ClusterIP"
    prism    = "ClusterIP"
  }

  # Volumes for each component; set the StorageClass in terraform.tfvars
  persistence = {
    ingestor = {
      staging = {
        enabled      = true
        size         = "5Gi"
        storageClass = var.storage_class
      }
    }
    querier = {
      hotTier = {
        enabled      = true
        size         = "15Gi"
        storageClass = var.storage_class
      }
    }
    prism = {
      persistence = {
        enabled = false
      }
      cache = {
        enabled      = true
        size         = "5Gi"
        storageClass = var.storage_class
      }
    }
  }

  # Optional: put other chart settings in values.yaml beside this file
  # extra_values = [file("${path.module}/values.yaml")]
}
```

For OSS, delete the `image` block, every `prism` entry in `replica_count`, `resources`, `service_types`, and `persistence`, and the `querier` hot-tier entry in `persistence`. Keep the ingestor staging volume and all `parseable_env` values, including `cluster.secret`. The module supplies the OSS image when `image` is omitted.

[`versions.tf`](examples/distributed/versions.tf) configures the providers, and [`variables.tf`](examples/distributed/variables.tf) declares the inputs used above. From the repository root:

```bash
cp examples/distributed/terraform.tfvars.example examples/distributed/terraform.tfvars
```

Set these values in `examples/distributed/terraform.tfvars`:

```hcl
parseable_username = "admin"
parseable_password = "REPLACE_WITH_A_STRONG_PASSWORD"
cluster_secret     = "REPLACE_WITH_A_STABLE_CLUSTER_SECRET"

s3_url        = "REPLACE_WITH_S3_URL"
s3_bucket     = "REPLACE_WITH_EXISTING_BUCKET"
s3_region     = "REPLACE_WITH_REGION"
s3_access_key = "REPLACE_WITH_ACCESS_KEY"
s3_secret_key = "REPLACE_WITH_SECRET_KEY"
storage_class = "REPLACE_WITH_YOUR_STORAGE_CLASS"

# kube_context = "my-cluster" # Optional; otherwise uses the current context.
```

Generate `cluster_secret` once with `openssl rand -hex 8` and keep it stable across updates. Then run:

```bash
terraform -chdir=examples/distributed init
terraform -chdir=examples/distributed plan
terraform -chdir=examples/distributed apply
```

Run the printed port-forward command to open Parseable at `http://localhost:8000`.

## AWS EKS example

You need AWS credentials, the AWS CLI, Terraform, and `kubectl` on your machine.

The EKS example uses the root Parseable module with `create_aws_infrastructure = true`. It creates one EKS cluster across two availability zones, a managed node group, an S3 bucket, an IAM role for Parseable pods, a gp3 StorageClass, and distributed Enterprise Parseable. Parseable uses IRSA for S3, so no S3 access keys are needed. Set `aws_config.s3_bucket_name` in the module call if you need a specific name for the bucket. Leave `create_aws_infrastructure` false to install on an existing Kubernetes cluster.

This is the complete [`examples/aws-eks/main.tf`](examples/aws-eks/main.tf), including the service lookups used for the public endpoint outputs. The repository file uses the local module source; this block uses the Registry source for use after publication.

```hcl
module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  create_aws_infrastructure = true
  aws_config = {
    name                         = "parseable-eks"
    endpoint_public_access_cidrs = var.eks_api_access_cidrs

    # Set these for your expected workload.
    node = {
      instance_type = "t3.medium"
      count         = 2
      disk_size     = 30
    }

    # Optional: set a specific name for the new S3 bucket.
    s3_bucket_name = "parseable-eks-bucket"
  }

  namespace       = "parseable"
  release_name    = "parseable"
  chart_version   = "3.2.8"
  deployment_mode = "distributed"
  store_type      = "s3-store"

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
  }
  image = { enterprise = true, tag = "latest" }

  # Pod counts and CPU/memory for this example.
  replica_count = {
    ingestor = 2
    querier  = 1
    prism    = 1
  }

  resources = {
    ingestor = {
      requests = { cpu = "250m", memory = "1Gi" }
      limits   = { cpu = "500m", memory = "4Gi" }
    }
    querier = {
      requests = { cpu = "250m", memory = "1Gi" }
      limits   = { cpu = "500m", memory = "4Gi" }
    }
    prism = {
      requests = { cpu = "500m", memory = "1Gi" }
      limits   = { cpu = "1", memory = "2Gi" }
    }
  }

  # One public LoadBalancer for the UI and one for the ingestors.
  service_types = {
    ingestor = "LoadBalancer"
    querier  = "ClusterIP"
    prism    = "LoadBalancer"
  }

  # EBS volumes use gp3. Parseable's durable data goes to S3.
  persistence = {
    ingestor = {
      staging = {
        enabled      = true
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
    }
    querier = {
      hotTier = {
        enabled      = true
        size         = "50Gi"
        storageClass = "parseable-gp3"
      }
    }
    prism = {
      persistence = {
        enabled      = false
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
      cache = {
        enabled      = false
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
    }
  }
}

data "kubernetes_service_v1" "prism" {
  metadata {
    name      = "parseable-prism-service"
    namespace = "parseable"
  }

  depends_on = [module.parseable]
}

data "kubernetes_service_v1" "ingestor" {
  metadata {
    name      = "parseable-ingestor-service"
    namespace = "parseable"
  }

  depends_on = [module.parseable]
}
```

The example uses two `t3.medium` nodes, two ingestors, one querier, and one Prism. It creates a gp3 StorageClass for the pod volumes. Set a globally unique S3 bucket name in `main.tf`. The public LoadBalancers in this example are for testing. From the repository root:

```bash
cp examples/aws-eks/terraform.tfvars.example examples/aws-eks/terraform.tfvars
```

Set these values in `examples/aws-eks/terraform.tfvars`:

```hcl
aws_region           = "REPLACE_REGION"
eks_api_access_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]
parseable_username   = "admin"
parseable_password   = "REPLACE_WITH_A_STRONG_PASSWORD"
cluster_secret       = "REPLACE_WITH_A_STABLE_CLUSTER_SECRET"
```

```bash
# Find your public IP with: curl -s https://checkip.amazonaws.com
# Set a strong password and a stable cluster secret. Generate one with: openssl rand -hex 8
terraform -chdir=examples/aws-eks init
terraform -chdir=examples/aws-eks apply -target='module.parseable.module.aws_infrastructure'
aws eks update-kubeconfig --region <Replace_region> --name parseable-eks
terraform -chdir=examples/aws-eks apply
```

The first apply creates EKS. If you change the example's AWS region or cluster name, use those values in `aws eks update-kubeconfig`. The second apply installs Parseable after kubeconfig points to the new cluster. Terraform's target warning during the first apply is expected for this bootstrap step. If an address is pending, run `kubectl get svc -n parseable` and wait for an external address. Use your own HTTPS ingress or load balancer setup for production. The S3 bucket is retained if it contains data during destroy.

## Configuration

| Input | Use |
| --- | --- |
| `deployment_mode`, `store_type` | Choose standalone or distributed, and `local-store`, `s3-store`, `gcs-store`, or `blob-store`. Distributed requires an object store. |
| `parseable_env` | Required. Supply `username` and `password` to create a Secret, or only `secretName` to use an existing Secret. The default name for a created Secret is `parseable-env-secret`. |
| `persistence` | Required. Use `standalone` for standalone mode, or `ingestor`, `querier`, and Enterprise `prism` for distributed mode. |
| `image` | Omit for OSS and tag `latest`; set `enterprise = true` for Enterprise. You can override the image repository, tag, and pull policy. |
| `chart_version` | Omit for the latest chart on a new install, or pin version 3.2.8 or later. |
| `namespace`, `release_name`, `create_namespace` | Set the namespace and release name; namespace creation is enabled by default. |
| `replica_count`, `resources`, `affinity`, `service_types` | Optional workload settings by component. |
| `extra_values` | Additional Helm YAML values, applied after the module's values. |
| `create_aws_infrastructure`, `aws_config` | Optional EKS, S3, and IAM setup. The default is `false`; set it to `true` to create AWS infrastructure. Configure the AWS provider's region in the caller. |

The distributed example passes admin credentials, `cluster.secret`, and the S3 URL, bucket, region, and access keys in `parseable_env`. An existing Secret must contain the keys needed by the selected store. With `create_aws_infrastructure = true`, the module creates EKS and an S3 bucket and fills in the S3 URL, region, and bucket for its managed Secret.

To change a Secret created by this module, update `parseable_env` and increase `parseable_env_revision`. If the revision was omitted at install time, use `2` for the first change. For an existing Secret, update it yourself before increasing the revision to restart pods.

For chart settings beyond the module inputs, pass a values file:

```hcl
extra_values = [file("${path.module}/parseable-values.yaml")]
```

Keep credentials out of `extra_values`, because Helm values are stored in Terraform state. See the [chart values](https://github.com/parseablehq/helm-charts/blob/main/charts/parseable/values.yaml) for supported settings.

## Outputs

The module returns `release_name`, `namespace`, `http_endpoint`, `port_forward_command`, `status`, and `env_secret_name`. It also returns the EKS cluster name, AWS region, and S3 bucket name when it creates AWS infrastructure. From the repository root, run `terraform -chdir=examples/standalone output` after applying the standalone example; replace the path with `examples/distributed` or `examples/aws-eks` for those examples. The module's `http_endpoint` is in-cluster; the EKS example outputs public `prism_endpoint` and `ingestor_endpoint` addresses.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

This repository is licensed under the [GNU Affero General Public License v3.0](LICENSE).
