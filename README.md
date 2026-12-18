# Terraform Kubernetes - Parseable

Terraform module for deploying Parseable on Kubernetes with the official Helm chart. The module can use an existing cluster or create EKS, S3, and IAM.

**Helm chart:** [Parseable Helm chart](https://github.com/parseablehq/helm-charts/tree/main/charts/parseable)

## Kubernetes prerequisites

- Terraform 1.11 or later. For an existing cluster, you need a kubeconfig context with permissions to install Parseable. 
- For an existing cluster, a StorageClass for persistent volumes. Check available names with `kubectl get storageclass`. The EKS example creates its own.

## Examples

| Example | Deployment |
| --- | --- |
| [`examples/standalone`](examples/standalone/) | One Enterprise pod with local storage. Remove the `image` block for OSS. |
| [`examples/distributed`](examples/distributed/) | Enterprise ingestor, querier, and Prism with S3-compatible storage. Remove Enterprise and Prism settings for OSS. |
| [`examples/aws-eks`](examples/aws-eks/) | One EKS cluster and a distributed Enterprise Parseable install. |

## Kubernetes standalone example

Start with [`examples/standalone/main.tf`](examples/standalone/main.tf). Its module call uses the repository root (`source = "../.."`), creates one Enterprise pod, and stores data on Kubernetes volumes. The main settings are:

```hcl
module "parseable" {
  source = "../.."

  namespace       = "parseable"
  release_name    = "parseable"
  chart_version   = "3.2.8"
  deployment_mode = "standalone"
  store_type      = "local-store"

  image = {
    enterprise = true
    image      = "quay.io/parseablehq/parseable-enterprise"
    tag        = "latest"
  }

  parseable_env = {
    username = var.parseable_username
    password = var.parseable_password
  }

  persistence = {
    standalone = {
      data    = { enabled = true, size = "10Gi", storageClass = var.storage_class }
      staging = { enabled = true, size = "10Gi", storageClass = var.storage_class }
    }
  }
}
```

The example's [`versions.tf`](examples/standalone/versions.tf) configures the Helm and Kubernetes providers. Put your values in `terraform.tfvars`:

```hcl
parseable_username = "admin"
parseable_password = "REPLACE_WITH_A_STRONG_PASSWORD"
storage_class      = "REPLACE_WITH_YOUR_STORAGE_CLASS"

# kube_context = "my-cluster" # Optional; otherwise uses the current context.
```

Run from the repository root:

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your password and StorageClass.
terraform init
terraform plan
terraform apply
```

Run the printed port-forward command and open `http://localhost:8000`. Remove the `image` block from `main.tf` to use OSS.

## Kubernetes distributed example

[`examples/distributed/main.tf`](examples/distributed/main.tf) uses the same module with `deployment_mode = "distributed"` and `store_type = "s3-store"`. It passes the admin credentials, shared cluster secret, and object-store settings through `parseable_env`.

```hcl
module "parseable" {
  source          = "../.."
  deployment_mode = "distributed"
  store_type      = "s3-store"

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "s3.url"         = var.s3_url
    "s3.bucket"      = var.s3_bucket
    "s3.region"      = var.s3_region
    "s3.access.key"  = var.s3_access_key
    "s3.secret.key"  = var.s3_secret_key
  }

  # See main.tf for Enterprise image, replica counts, resources, and volumes.
}
```

Fill in `examples/distributed/terraform.tfvars` with:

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
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your credentials, bucket, and StorageClass.
terraform init
terraform plan
terraform apply
```

Run the printed port-forward command to open Parseable at `http://localhost:8000`.

## AWS EKS example

You need AWS credentials, the AWS CLI, Terraform, and `kubectl` on your machine.

The EKS example uses the root Parseable module with `create_aws_infrastructure = true`. It creates one EKS cluster across two availability zones, a managed node group, an S3 bucket, an IAM role for Parseable pods, a gp3 StorageClass, and distributed Enterprise Parseable. Parseable uses IRSA for S3, so no S3 access keys are needed. Set `aws_config.s3_bucket_name` in the module call if you need a specific name for the bucket. Leave `create_aws_infrastructure` false to install on an existing Kubernetes cluster.

[`examples/aws-eks/main.tf`](examples/aws-eks/main.tf) enables AWS infrastructure and sets the node size, pod counts, and volumes. These are its key settings; run the linked complete file, which also sets the required volumes:

```hcl
module "parseable" {
  source                    = "../.."
  create_aws_infrastructure = true
  aws_config = {
    name                         = "parseable-eks"
    endpoint_public_access_cidrs = var.eks_api_access_cidrs
    node                         = { instance_type = "t3.medium", count = 2, disk_size = 30 }
    s3_bucket_name               = "parseable-eks-bucket"
  }

  deployment_mode = "distributed"
  store_type      = "s3-store"
  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
  }

  # See main.tf for image, replica counts, resources, services, and volumes.
}
```

The example uses two `t3.medium` nodes, two ingestors, one querier, and one Prism. It creates a gp3 StorageClass for the pod volumes. Set a globally unique S3 bucket name in `main.tf`. Fill in `terraform.tfvars` with:

```hcl
aws_region           = "REPLACE_REGION"
eks_api_access_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]
parseable_username   = "admin"
parseable_password   = "REPLACE_WITH_A_STRONG_PASSWORD"
cluster_secret       = "REPLACE_WITH_A_STABLE_CLUSTER_SECRET"
```

```bash
cp terraform.tfvars.example terraform.tfvars
# Find your public IP with: curl -s https://checkip.amazonaws.com
# Set a strong password and a stable cluster secret. Generate one with: openssl rand -hex 8
terraform init
terraform apply -target='module.parseable.module.aws_infrastructure'
aws eks update-kubeconfig --region <Replace_region> --name parseable-eks
terraform apply
```

The first apply creates EKS. If you change the example's AWS region or cluster name, use those values in `aws eks update-kubeconfig`. The second apply installs Parseable after kubeconfig points to the new cluster. Terraform's target warning during the first apply is expected for this bootstrap step. If an address is pending, run `kubectl get svc -n parseable` and wait for an external address. These public LoadBalancers are for testing; use your own HTTPS ingress or load balancer setup for production. The S3 bucket is retained if it contains data during destroy.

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

The module returns `release_name`, `namespace`, `http_endpoint`, `port_forward_command`, `status`, and `env_secret_name`. It also returns the EKS cluster name, AWS region, and S3 bucket name when it creates AWS infrastructure. Run `terraform output` after applying an example. The module's `http_endpoint` is in-cluster; the EKS example outputs public `prism_endpoint` and `ingestor_endpoint` addresses.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

This repository is licensed under the [GNU Affero General Public License v3.0](LICENSE).
