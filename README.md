# k8-delivery-actions

Generic GitHub Actions delivery to Kubernetes: build a service, push its image, and release it with a shared
Helm chart — one reusable workflow for every service, project and environment (dev, it, uat, prod, ...).
Nothing in this repository is project-specific or secret; every setting comes from the calling repository.

| Path | What it is |
|---|---|
| `.github/workflows/deploy.yml` | Reusable workflow (`workflow_call`): build → image → namespace/secrets → Helm → health check |
| `charts/microservice/` | The shared Helm chart (Deployment, Service, env ConfigMap). Copy of `k8-delivery-pipeline/resources/charts/microservice`, the one Jenkins uses |
| `examples/caller-deploy.yml` | The thin workflow a service repository adds |
| `scripts/configure-environment.sh` | Stores an environment's target and credentials in many repositories at once (`gh`) |
| `scripts/deploy-all.sh` | Deploys a whole project to one environment, in waves |

## Onboarding a service

1. Copy `examples/caller-deploy.yml` to `.github/workflows/deploy.yml`. Callers pass their settings and secrets
   explicitly (`secrets: inherit` does not cross organizations).
2. Add `k8-deploy/k8-manifests/values.yaml` (chart values: `containerPort`, `service`, `env`, `existingSecret`,
   `resources`, ...). Optional `values-<env>.yaml` holds the per-environment differences (e.g. `replicaCount: 0`).
3. Optional: `k8-deploy/k8-manifests/extra/*.yaml` (applied before the release, `${NAMESPACE}` and `${ENVIRONMENT}`
   expanded), `k8-deploy/hooks/pre-build.sh` (may append `KEY=VALUE` docker build args to `$BUILD_ARGS_FILE`) and
   `k8-deploy/hooks/post-deploy.sh` (`$PUBLIC_URL`, `$NAMESPACE`, `$SERVICE`, `$ENVIRONMENT` and kubectl are available).

Build: a repository with `pom.xml` is built with Maven, `mvn package -DskipTests <maven_args>` (`maven_dependencies` are
cloned over SSH and installed first);
anything else is built by its `Dockerfile` alone.

## Per-environment settings (in each calling repository)

| Name | Kind | Content |
|---|---|---|
| `K8S_TARGET_<ENV>` | variable | `{"cloud":"aks","cluster":"…","resourceGroup":"" (auto when only one),"location":"eastus","registry":"<acr name>","namespace":"…","nodeSize":"Standard_D2s_v3","nodeCount":3,"provision":true}` — or `"cloud":"kubeconfig"` for any other cluster |
| `CLOUD_CREDENTIALS_<ENV>` | secret | aks: service principal `{"clientId","clientSecret","tenantId","subscriptionId"}`; kubeconfig: `{"kubeconfig":"<base64>","registry":{"server","username","password"}}` |
| `APP_SECRETS_<ENV>` | secret | JSON map, becomes the Kubernetes Secret `<service>-secrets` (reference it with `existingSecret`) |
| `GIT_DEPLOY_KEYS` | secret | Read-only deploy keys of private build dependencies, concatenated; each key's comment is `git@github.com:<owner>/<repo>.git` |

`provision: true` creates the ACR and AKS cluster when missing and scales the node pool to `nodeCount`; leave it
`false` for shared or production clusters. On AKS the nodes pull with the service principal (`registry-pull` secret),
so no role assignment is needed.

```bash
scripts/configure-environment.sh -e dev -o my-org -t dev-target.json -c dev-sp.json -k deploy-keys svc-a svc-b ui
scripts/deploy-all.sh -e dev -o my-org "config" "svc-a svc-b" "ui"
```

Environments with no `K8S_TARGET_<ENV>` fail fast with a clear message.
