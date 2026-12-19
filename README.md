# shield-delivery-actions

Deploy any app to Kubernetes from GitHub Actions: **pick an environment, click Run**.
It handles Java (Maven or Gradle, Spring Boot), Node (React, Angular or Vue single-page apps, and Node servers), Python (FastAPI, Flask or Django), .NET and Go.

This repository holds only the **GitHub Actions engine**. Everything shared lives in [shield-delivery-pipeline](https://github.com/enterprise-spring-commons/shield-delivery-pipeline) (private), which the Jenkins pipeline uses too:
- the stacks;
- the Helm chart;
- the delivery steps (`bin/shield`).

Nothing project-specific lives in enterprise-spring-commons. Each project keeps its own **config repository**, with its `environments/<env>.yaml` (dev, it, uat, prod, ci), its `projects/<project>.yaml` and its Deploy Center workflow. The app callers name it in `config_repository`. Templates: `shield-delivery-pipeline/examples/`, and `templates/deploy-service.yml` here.

| Path | What |
|---|---|
| `.github/workflows/deploy.yml` | The reusable workflow. It checks out shield-delivery-pipeline and the project's config repository, then runs `shield resolve → build → connect → image → deploy → verify`. |
| `.github/workflows/self-test.yml` | Deploys one sample app per stack to a throwaway kind cluster, and tests the environment guards. |
| `templates/` | The files an app repository needs (`caller-deploy.yml`, `Jenkinsfile`, `app.yaml`), and the Deploy Center workflow for a config repository (`deploy-service.yml`). |
| `examples/apps/` | Sample apps: spring-maven, spring-gradle, express, react-vite, angular, fastapi, flask, django, dotnet-minimal, go-http. |
| `scripts/configure-environment.sh` | Sets an environment's secrets on many repositories at once. |
| `scripts/deploy-all.sh` | Deploys a whole project in waves, for example config service, then the APIs, then the gateway, then the UI. |

## For developers: deploying
1. Open your repository → **Actions** → **Deploy** → **Run workflow**.
2. Pick the **environment**. For `prod`, also type the service name in **confirm**.
3. Click **Run workflow**. The run summary shows the image, the namespace and the public URL, if there is one.

`ci` deploys to a throwaway cluster inside the runner. It needs no cloud account, so you can try a change there before dev.

**Build only** builds the image without deploying it. In `ci` the image is only loaded into the throwaway cluster; in other environments it's also pushed to the registry.

## Onboarding an app (once per repository)
1. Copy `templates/caller-deploy.yml` to `.github/workflows/deploy.yml` and set `config_repository` to the project's config repository. It's then the same file in every repository of the project.
2. Copy `templates/Jenkinsfile` to `k8-deploy/ci-pipeline/Jenkinsfile`, if the project also uses Jenkins.
3. Add `k8-deploy/app.yaml` (see `templates/app.yaml`). Every key is optional. A typical file:
   ```yaml
   stack: python
   run: uvicorn main:app --host 0.0.0.0 --port 8000
   ```
4. Optional, under `k8-deploy/`:

   | File | Purpose |
   |---|---|
   | `k8-manifests/values.yaml` | Chart values: port, env, resources, service type, replicas. |
   | `k8-manifests/values-<env>.yaml` | Per-environment overrides. |
   | `k8-manifests/extra/*.yaml` | Extra manifests applied before the app. |
   | `hooks/pre-build.sh` | Runs before the image build. |
   | `hooks/post-deploy.sh` | Runs after a healthy deploy. |
5. Set the secrets:
   ```bash
   scripts/configure-environment.sh -e dev -o my-org -c sp.json -k deploy-keys -C config-key my-repo
   scripts/configure-environment.sh -e dev -o my-org -a my-repo-secrets.json my-repo
   ```

   | Secret | Content |
   |---|---|
   | `CLOUD_CREDENTIALS_<ENV>` | AKS: `{"clientId","clientSecret","tenantId","subscriptionId"}`. Any other cluster: `{"kubeconfig":"<base64>","registry":{"server","username","password"}}`. `ci` needs none. |
   | `APP_SECRETS_<ENV>` | A JSON object. It becomes the Kubernetes Secret `<service>-secrets`, and the chart loads it as environment variables. |
   | `GIT_DEPLOY_KEYS` | Read-only SSH deploy keys, concatenated. One is for shield-delivery-pipeline; add one per private build dependency. Each key's comment is `git@github.com:<owner>/<repo>.git`. |
   | `CONFIG_DEPLOY_KEY` | The read-only deploy key of the project's config repository, with the comment `git@github.com:<org>/<config repo>.git`. |

   On the free GitHub plan there are no organization secrets, so every repository holds its own copy. The script sets many repositories in one go.

## How a deploy is assembled
- **Environment:** `environments/<env>.yaml` in the project's config repository sets the cloud (`aks`, `kubeconfig`, `utho` or `kind`), cluster, registry, namespace pattern (`{project}-dev`), node size and count, and whether to provision. It also has `enabled`, `requireConfirmation` and chart values. A `projects.<name>` section overrides any of these for one project.
  - Environments not yet filled in (`enabled: false`) fail at once with `Environment 'uat' is not configured yet`.
  - `requireConfirmation` (prod) refuses to run unless **confirm** is the service name.
- **Stack:** `shield-delivery-pipeline/stacks/<stack>/` holds the builder image and `build.sh` (run in a container, the same under Jenkins), the default Dockerfile and default chart values (port, probes, user id, resources).
  - An app's own `Dockerfile` wins over the stack's.
  - `builderImage: none` skips the build step, for multi-stage Dockerfiles.
- **Helm values,** in order: the chart's defaults, then the stack's, then the environment's, then the app's `values.yaml`, then its `values-<env>.yaml`.

## Deploy Center inputs (optional)

The Deploy Center (`templates/deploy-service.yml`, copied into the project's config repository and started from Jenkins `<project>/deploy-center`) calls `deploy.yml@v2` from there. It uses these optional inputs, which app callers do not need:

| Input / secret | |
|---|---|
| `app_repository`, `app_ref` | check out the app from `owner/name@ref` instead of the calling repository; read with `github_app_id` + `github_app_private_key` (a GitHub App token) or `app_repository_token` |
| `app_secrets_key` | `app_secrets` holds one object per service; this key picks the app's |
| `snow_request` | ServiceNow change: in the summary and as the Deployment annotation `shield.io/change-request` |
| `sonar_scan`, `fortify_scan`, `blackduck_scan` | scans after the build. A failed quality gate or policy check stops the deploy. Secrets: `sonar_token`, `sonar_host_url`; `fortify_ssc_url`, `fortify_ssc_token`, `fortify_sc_sast_token`; `blackduck_url`, `blackduck_api_token` |

## Versions
- Callers use `@v2`, which is moved forward for compatible changes.
- The stacks and steps come from shield-delivery-pipeline `main`, by default. Pin them with the `pipeline_ref` input. The environments come from `config_repository` at `config_ref` (`main`). Without a config repository, the generic `examples/` apply, which is enough for `ci`.
- `v1` is the older Maven-only workflow; it's kept so old runs still resolve.
