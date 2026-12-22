resource "kubernetes_secret_v1" "env" {
  count = nonsensitive(length(local.env_secret_data) > 0) ? 1 : 0

  metadata {
    name      = local.env_secret_name
    namespace = var.namespace
  }

  data_wo          = local.env_secret_data
  data_wo_revision = coalesce(var.parseable_env_revision, 1)

  depends_on = [kubernetes_namespace_v1.parseable]
}
