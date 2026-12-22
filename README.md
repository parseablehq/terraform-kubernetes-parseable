# Terraform Kubernetes Parseable 

Create a Kubernetes cluster and object storage on AWS, Azure, or Google Cloud, then install Parseable with Terraform.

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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_helm"></a> [helm](#requirement\_helm) | >= 3.0.0, < 4.0.0 |
| <a name="requirement_kubernetes"></a> [kubernetes](#requirement\_kubernetes) | >= 3.2.1, < 4.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_helm"></a> [helm](#provider\_helm) | >= 3.0.0, < 4.0.0 |
| <a name="provider_kubernetes"></a> [kubernetes](#provider\_kubernetes) | >= 3.2.1, < 4.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [helm_release.parseable](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [helm_release.traefik](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [kubernetes_namespace_v1.parseable](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/namespace_v1) | resource |
| [kubernetes_secret_v1.env](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/secret_v1) | resource |
| [kubernetes_service_v1.traefik](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/data-sources/service_v1) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_affinity"></a> [affinity](#input\_affinity) | Optional Kubernetes pod affinity by node: standalone, ingestor, querier, or prism. Use the chart's affinity object for each node. | `any` | `{}` | no |
| <a name="input_chart_version"></a> [chart\_version](#input\_chart\_version) | Optional Parseable Helm chart version (3.2.8 or later). Omit to install the latest available chart. | `string` | `null` | no |
| <a name="input_cluster_secret"></a> [cluster\_secret](#input\_cluster\_secret) | Optional distributed cluster Secret override: enabled, secretName, and secretKey. | `any` | `null` | no |
| <a name="input_create_namespace"></a> [create\_namespace](#input\_create\_namespace) | Create the namespace. Set false if it already exists and is managed elsewhere. | `bool` | `true` | no |
| <a name="input_deployment_mode"></a> [deployment\_mode](#input\_deployment\_mode) | Parseable deployment mode: standalone or distributed. | `string` | n/a | yes |
| <a name="input_enterprise_image_pull_secrets"></a> [enterprise\_image\_pull\_secrets](#input\_enterprise\_image\_pull\_secrets) | Kubernetes imagePullSecrets references for Enterprise, for example [{ name = "registry-secret" }]. | `list(object({ name = string }))` | `null` | no |
| <a name="input_env"></a> [env](#input\_env) | Environment variables by component: standalone, ingestor, querier, or prism. | `map(map(string))` | `{}` | no |
| <a name="input_fullname_override"></a> [fullname\_override](#input\_fullname\_override) | Optional chart full name override. | `string` | `null` | no |
| <a name="input_gcs_credentials"></a> [gcs\_credentials](#input\_gcs\_credentials) | Existing GCS credential Secret settings: secretName, secretKey, and mountPath. | `any` | `null` | no |
| <a name="input_image"></a> [image](#input\_image) | Set enterprise=true for Enterprise. Omit tag to use latest, image to use the matching repository, or pull\_policy to use Always. | <pre>object({<br/>    enterprise  = optional(bool, false)<br/>    image       = optional(string, "")<br/>    tag         = optional(string, "latest")<br/>    pull_policy = optional(string, "Always")<br/>  })</pre> | `{}` | no |
| <a name="input_image_pull_secrets"></a> [image\_pull\_secrets](#input\_image\_pull\_secrets) | Kubernetes imagePullSecrets references for OSS, for example [{ name = "registry-secret" }]. | `list(object({ name = string }))` | `null` | no |
| <a name="input_init_containers"></a> [init\_containers](#input\_init\_containers) | Readiness-wait init container settings for ingestor and querier. | `any` | `{}` | no |
| <a name="input_name_override"></a> [name\_override](#input\_name\_override) | Optional chart name override. | `string` | `null` | no |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | Namespace where Parseable and its Secrets live. | `string` | `"parseable"` | no |
| <a name="input_node_selectors"></a> [node\_selectors](#input\_node\_selectors) | Optional Kubernetes nodeSelector labels by component: standalone, ingestor, querier, or prism. | `map(map(string))` | `{}` | no |
| <a name="input_parseable_env"></a> [parseable\_env](#input\_parseable\_env) | Required env Secret configuration. Set username, password, and other env keys to create a Secret (optional secretName), or set only secretName to use an existing Secret. | `map(string)` | n/a | yes |
| <a name="input_parseable_env_revision"></a> [parseable\_env\_revision](#input\_parseable\_env\_revision) | Optional revision. If omitted, the managed Secret starts at revision 1. Set 2 for its first credential change, then increment for each change. For an existing Secret, update it yourself before incrementing to restart pods. | `number` | `null` | no |
| <a name="input_persistence"></a> [persistence](#input\_persistence) | Required chart persistence settings for the selected deployment mode: standalone (data, staging), or distributed ingestor (staging), querier (hotTier), and prism (persistence, cache). Use chart field names such as storageClass. | `any` | n/a | yes |
| <a name="input_pod_annotations"></a> [pod\_annotations](#input\_pod\_annotations) | Pod annotations by component. Module-managed Secret revision annotations are added automatically. | `map(map(string))` | `{}` | no |
| <a name="input_pod_labels"></a> [pod\_labels](#input\_pod\_labels) | Pod labels by component. | `map(map(string))` | `{}` | no |
| <a name="input_pod_security_context"></a> [pod\_security\_context](#input\_pod\_security\_context) | Pod securityContext for OSS pods. | `any` | `null` | no |
| <a name="input_priority_class_names"></a> [priority\_class\_names](#input\_priority\_class\_names) | Existing Kubernetes PriorityClass name by component. | `map(string)` | `{}` | no |
| <a name="input_readiness_probes"></a> [readiness\_probes](#input\_readiness\_probes) | Kubernetes readinessProbe settings by component. | `any` | `{}` | no |
| <a name="input_release_name"></a> [release\_name](#input\_release\_name) | Helm release name. | `string` | `"parseable"` | no |
| <a name="input_replica_count"></a> [replica\_count](#input\_replica\_count) | Optional replica counts for distributed ingestor, querier, and prism nodes. Omitted nodes use chart defaults. | `map(number)` | `{}` | no |
| <a name="input_resources"></a> [resources](#input\_resources) | Optional CPU and memory requests/limits by node: standalone, ingestor, querier, or prism. Omitted nodes use chart defaults. | <pre>map(object({<br/>    requests = map(string)<br/>    limits   = map(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_security_context"></a> [security\_context](#input\_security\_context) | Container securityContext shared by Parseable pods. | `any` | `null` | no |
| <a name="input_service_account"></a> [service\_account](#input\_service\_account) | Optional Parseable Helm chart serviceAccount settings. Set annotations for cloud IAM roles, and use create=false with name for an existing ServiceAccount. | <pre>object({<br/>    create      = optional(bool, true)<br/>    name        = optional(string, "parseable")<br/>    annotations = optional(map(string), {})<br/>  })</pre> | `null` | no |
| <a name="input_service_monitor"></a> [service\_monitor](#input\_service\_monitor) | Optional metrics ServiceMonitor settings. Requires the ServiceMonitor CRD in the cluster. | `any` | `null` | no |
| <a name="input_service_ports"></a> [service\_ports](#input\_service\_ports) | Kubernetes Service port by component. | `map(number)` | `{}` | no |
| <a name="input_service_types"></a> [service\_types](#input\_service\_types) | Optional Kubernetes Service type by node: standalone, ingestor, querier, or prism. Omitted nodes use chart defaults. | `map(string)` | `{}` | no |
| <a name="input_store_type"></a> [store\_type](#input\_store\_type) | Helm chart storage type. | `string` | n/a | yes |
| <a name="input_termination_grace_period_seconds"></a> [termination\_grace\_period\_seconds](#input\_termination\_grace\_period\_seconds) | Pod termination grace period in seconds by component. | `map(number)` | `{}` | no |
| <a name="input_tolerations"></a> [tolerations](#input\_tolerations) | Kubernetes pod tolerations by component. | `any` | `{}` | no |
| <a name="input_topology_spread_constraints"></a> [topology\_spread\_constraints](#input\_topology\_spread\_constraints) | Kubernetes topology spread constraints by component. | `any` | `{}` | no |
| <a name="input_traefik"></a> [traefik](#input\_traefik) | Install Traefik with one public LoadBalancer. Port 8000 serves Parseable; distributed mode also exposes ingestor on port 8001. | `bool` | `false` | no |
| <a name="input_traefik_allowed_cidrs"></a> [traefik\_allowed\_cidrs](#input\_traefik\_allowed\_cidrs) | Public IP ranges allowed to reach the Traefik LoadBalancer on both ports. Empty means unrestricted. | `list(string)` | `[]` | no |
| <a name="input_wait_image"></a> [wait\_image](#input\_wait\_image) | Image settings for readiness-wait init containers. | `any` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_env_secret_name"></a> [env\_secret\_name](#output\_env\_secret\_name) | Name of the environment Secret used by Parseable. |
| <a name="output_http_endpoint"></a> [http\_endpoint](#output\_http\_endpoint) | In-cluster HTTP endpoint for the selected Parseable Service. |
| <a name="output_namespace"></a> [namespace](#output\_namespace) | Kubernetes namespace where Parseable is deployed. |
| <a name="output_port_forward_command"></a> [port\_forward\_command](#output\_port\_forward\_command) | Command to access Parseable at http://localhost:8000. |
| <a name="output_public_http_endpoint"></a> [public\_http\_endpoint](#output\_public\_http\_endpoint) | Public Parseable HTTP endpoint on port 8000 when Traefik has an external address. |
| <a name="output_public_ingestor_endpoint"></a> [public\_ingestor\_endpoint](#output\_public\_ingestor\_endpoint) | Public direct ingestion endpoint on port 8001 for distributed mode with Traefik. |
| <a name="output_release_name"></a> [release\_name](#output\_release\_name) | Helm release name. |
| <a name="output_status"></a> [status](#output\_status) | Helm release status. |
| <a name="output_traefik_service"></a> [traefik\_service](#output\_traefik\_service) | Traefik LoadBalancer Service name when enabled. |
<!-- END_TF_DOCS -->

## License

This repository is licensed under the [GNU Affero General Public License v3.0](LICENSE).
