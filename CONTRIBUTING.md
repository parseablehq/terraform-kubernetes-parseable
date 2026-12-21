# Contributing

Thanks for contributing to the Parseable Terraform module. Issues, documentation fixes, and module improvements are welcome.

## Make a change

1. Open an issue first for changes to the module's public inputs, outputs, or deployment behavior.
2. Fork this repository to your GitHub account and clone your fork.
3. Create a branch in your fork and make your change. Update the relevant example and README when user-facing behavior changes.
4. Run the checks below. Keep credentials, kubeconfig files, Terraform state, and plan files out of your commits.
5. Push your branch to your fork and open a pull request against this repository's default branch. Describe the change and the checks you ran.

## Check your work

Use Terraform 1.11 or later. Run these commands from the repository root:

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform test
tflint --init
tflint
```

For each example you change, initialize and validate that directory too. For example:

```bash
terraform -chdir=examples/standalone init -backend=false
terraform -chdir=examples/standalone validate
```

The examples are in `examples/standalone`, `examples/distributed`, and `examples/aws-eks`. Validation and the mocked module tests do not create cloud or Kubernetes resources. GitHub Actions runs format, validation, tests, and TFLint for pull requests to `main`, pushes to `main`, and version tags. Trivy scans the standalone and distributed examples; high and critical findings fail the security job. The AWS EKS example is excluded from that scan.
