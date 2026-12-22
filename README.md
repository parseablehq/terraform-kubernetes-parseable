# Parseable Terraform

Create a Kubernetes cluster and object storage on AWS, Azure, or Google Cloud, then install Parseable on that cluster with Terraform.

This repository has two parts:

| Part | What it does |
| --- | --- |
| `modules/*-infrastructure` | Creates cloud resources such as the cluster, worker nodes, network, and object storage. |
| Root module (`.`) | Installs Parseable into a Kubernetes cluster using the [official Helm chart](https://github.com/parseablehq/helm-charts/tree/main/charts/parseable). It can create the namespace and Secret, and optionally expose Parseable through Traefik. |

## Where to start

| You have... | Start with... |
| --- | --- |
| An AWS account and want a new EKS cluster with Parseable | [AWS guide](examples/aws/README.md) |
| An Azure subscription and want a new AKS cluster with Parseable | [Azure guide](examples/azure/README.md) |
| A Google Cloud project and want a new GKE cluster with Parseable | [Google Cloud guide](examples/gcp/README.md) |
| An existing Kubernetes cluster and only need to install Parseable | The [Parseable Helm chart](https://github.com/parseablehq/helm-charts/tree/main/charts/parseable) is the direct route. Use this root module if you already manage application releases with Terraform. |

## Usage

For an existing Kubernetes cluster, this example installs standalone OSS with local storage. It expects a default StorageClass and an existing `parseable-env-secret` in the `parseable` namespace with `username` and `password` keys. Use the desired cluster as your active kubeconfig context, then point both providers at that kubeconfig:

```hcl
provider "kubernetes" {
  config_path = "~/.kube/config"
}

provider "helm" {
  kubernetes = {
    config_path = "~/.kube/config"
  }
}

module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  create_namespace = false # The existing Secret already lives in this namespace.
  deployment_mode  = "standalone"
  store_type       = "local-store"
  parseable_env    = { secretName = "parseable-env-secret" }

  persistence = {
    standalone = {
      data    = { enabled = true, size = "10Gi" }
      staging = { enabled = true, size = "5Gi" }
    }
  }
}
```

To create a new cloud cluster, object store, and Parseable together, start with the AWS, Azure, or Google Cloud guide above. The [AWS](modules/aws-infrastructure/README.md), [Azure](modules/azure-infrastructure/README.md), and [Google Cloud](modules/gcp-infrastructure/README.md) infrastructure modules create cloud resources; this root module installs Parseable afterward.

## How a cloud example works

Each cloud example has two folders. Run them in order:

1. **`infra/` creates the cloud resources.** It sets up a Kubernetes cluster and workers, the network they need, and an object store for Parseable data.
2. **`app/` installs Parseable.** It reads the cluster and storage details from the infra Terraform state, connects to the new cluster, and calls the root module. The root module creates the Kubernetes resources and installs the Parseable. The cloud examples also enable Traefik with one public load balancer for the UI and ingestion.

This is two Terraform configurations and two applies. The sample uses local state; each cloud guide explains how to use a remote state backend. The object store for **Parseable data** is separate from any bucket or container you use for **Terraform state**.

| Cloud | What `infra/` creates | What `app/` installs |
| --- | --- | --- |
| [AWS](examples/aws/README.md) | VPC, EKS, worker groups, EBS CSI, private S3 bucket, and IAM access to the bucket | Enterprise distributed Parseable, Kubernetes Secrets and volumes, and Traefik |
| [Azure](examples/azure/README.md) | Virtual network, AKS, node pools, and private Blob storage | Enterprise distributed Parseable, Kubernetes Secret and volumes, and Traefik |
| [Google Cloud](examples/gcp/README.md) | VPC, GKE, node pools, private Cloud Storage bucket, and storage credentials | Enterprise distributed Parseable, Kubernetes Secrets and volumes, and Traefik |

These are small test deployments with two workers. Read the cloud guide for the exact resources, settings to fill in, commands, and cleanup order. Adjust worker capacity, replicas, storage, and public access for your workload.

**Testing only:** The examples expose Parseable through public HTTP without TLS. Credentials and ingestion traffic are not encrypted on that connection. The Parseable data buckets also have no versioning or soft delete configured, so these examples do not provide recovery from accidental object deletion or overwrite. Before production use, add HTTPS and a data backup or recovery policy that fits your retention requirements.

## What the root module supports

The root module uses the Helm and Kubernetes Terraform providers. It supports these Parseable layouts:

| Layout | Pods | Storage |
| --- | --- | --- |
| Standalone OSS or Enterprise | One Parseable pod | Local storage or a supported object store |
| Distributed OSS | Ingestor and querier | Object store required |
| Distributed Enterprise | Ingestor, querier, and Prism | Object store required |

The module call sets `deployment_mode`, `store_type`, and `image` (omit `image` for OSS). It also accepts `parseable_env` to create a Kubernetes Secret or use an existing one, and `persistence` for the required volumes. You can set replicas, resources, scheduling, services, and other supported chart options through module inputs; see [variables.tf](variables.tf) for the complete list. If you omit `image`, the module selects the OSS image with tag `latest` and pull policy `Always`. Other omitted settings use the chart defaults.

When you change credentials in a module-managed `parseable_env`, increase `parseable_env_revision` to update the write-only Secret and restart Parseable pods. If you use an existing Secret, update it yourself, then increase the revision to restart the pods.

The cloud app examples choose Enterprise distributed mode and pass their cloud storage settings to the root module. To change that deployment, edit the `module "parseable"` block in the relevant `app/main.tf` and check the [Parseable chart values](https://github.com/parseablehq/helm-charts/tree/main/charts/parseable).

## Access and state

Without Traefik, the module returns an in-cluster endpoint and a `kubectl port-forward` command. With `traefik = true`, it also returns public UI and, for distributed mode, ingestor endpoints. The cloud examples use one load balancer: port 8000 for the UI and port 8001 for ingestion. Public IP ranges are controlled by `traefik_allowed_cidrs`.

Terraform state can contain sensitive values. Protect both `infra/` and `app/` state, especially in the Azure and Google Cloud examples, which pass storage credentials between them. See each cloud guide for remote state setup. Destroy `app/` before `infra/` so the cluster is still available while Parseable is removed.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

This repository is licensed under the [GNU Affero General Public License v3.0](LICENSE).
