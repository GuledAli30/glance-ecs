# Glance on AWS ECS Fargate

A production-style deployment of [Glance](https://github.com/glanceapp/glance), a self-hosted dashboard, on **AWS ECS Fargate**, provisioned with **modular Terraform** and shipped by **GitHub Actions using OIDC** (no static AWS keys).

🔗 **Live:** https://tm.guledali.co.uk  ·  ❤️ **Health:** https://tm.guledali.co.uk/health

![Live site](screenshots/tm.guledali.co.uk_.png)

---

## Architecture

![Architecture](architecture.png)

| Layer | Tech |
|---|---|
| App | Glance (Go) + custom `/health` route returning `{"status":"ok"}` |
| Container | Multi-stage Dockerfile → `distroless/static:nonroot` |
| Registry | Amazon ECR (immutable tags, scan on push) |
| Compute | ECS Fargate behind an ALB |
| TLS / DNS | ACM + Route 53 (subdomain delegated from Cloudflare) |
| IaC | Terraform modules: `vpc`, `ecr`, `acm`, `alb`, `ecs` · S3 backend with native locking |
| CI/CD | GitHub Actions: Terraform CI · Build & Push · Deploy (OIDC) |

---

## Repository structure

```
├── Dockerfile               # multi-stage, distroless, non-root
├── .dockerignore
├── glance.yml               # dashboard config (theme, banner, widgets)
├── internal/                # Glance source (+ /health route)
├── infra/
│   ├── bootstrap/           # GitHub OIDC provider + IAM role
│   ├── modules/{vpc,ecr,acm,alb,ecs}/
│   └── main.tf  variables.tf  outputs.tf  provider.tf
├── .github/workflows/
│   ├── terraform-ci.yml     # PRs: fmt, validate, tflint, plan
│   ├── build.yml            # push to main: build + push image (SHA tag)
│   └── deploy.yml           # after build: terraform apply + health check
├── screenshots/
```

---

## 1. App & container

- Added a `GET /health` handler returning `{"status":"ok"}`.
- Multi-stage build: `golang:alpine` builder → `gcr.io/distroless/static-debian12:nonroot` runtime (no shell, non-root, tiny image).
- The deployed version is injected at runtime via `APP_VERSION` and shown in the dashboard banner.

```bash
docker build -t glance .
docker run -p 80:8080 -e APP_VERSION=local glance
curl localhost/health   # {"status":"ok"}
```

![Container running](screenshots/terminal%20running.png)
![Localhost dashboard](screenshots/localhost.png)
![Local /health](screenshots/local%20health%20status.png)


## 2. ClickOps (round 1)

Built everything by hand in the console first (VPC, security groups, ACM, ALB, target group, ECS, Route 53), verified it, then tore it all down.

![ECR v1 image](screenshots/glance-ecr-v1.png)
![VPC](screenshots/glance-vpc.png)
![ACM certificate](screenshots/glance-acm.png)
![Target group healthy](screenshots/glance-tg-healthy.png)
![ECS service running](screenshots/ecs-glance-running.png)
![HTTPS certificate](screenshots/amazon%20certificate%20padlock.png)
![ClickOps live site](screenshots/tm.guledali.uk.png)


## 3. Terraform (round 2)

Modular Terraform recreating the same stack, with S3 remote state (`use_lockfile`). Every resource is tagged `Project=glance-ecs`, `ManagedBy=terraform`.

![terraform validate](screenshots/terraform%20validate.png)
![terraform plan](screenshots/terraform%20plan.png)
![terraform apply](screenshots/terraform%20apply.png)
![ECS running (Terraform)](screenshots/ecs-tf.png)
![Target group healthy (Terraform)](screenshots/glance-tg-tf.png)
![Route 53 records](screenshots/route%2053-tf.png)
![Live site (Terraform)](screenshots/Live-Site-tf.png)


## 4. CI/CD

| Workflow | Trigger | What it does |
|---|---|---|
| **Terraform CI** | PR touching `infra/`, manual | `fmt -check`, `validate`, `tflint`, `plan` |
| **Build & Push** | push to `main`, manual | builds the image, tags with short SHA, pushes to ECR |
| **Deploy** | after a successful build, manual (`image_tag` input) | `terraform apply`, waits for ECS to stabilise, curls `/health`, fails if unhealthy |

Authentication uses **GitHub OIDC**, with no AWS access keys stored anywhere.

![Pipelines](screenshots/ci%3Acd-pipelines.png)
![Deploy summary](screenshots/ci%3Acd-deploy.png)
![ECR SHA tag](screenshots/ecr-tag-cicd.png)

---

## Reproduce it

**Prerequisites:** AWS CLI, Terraform ≥ 1.10, Docker, a domain with a Route 53 hosted zone.

```bash
# 1. State bucket (one-off)
aws s3api create-bucket --bucket <bucket> --region eu-west-2 \
  --create-bucket-configuration LocationConstraint=eu-west-2
aws s3api put-bucket-versioning --bucket <bucket> --versioning-configuration Status=Enabled

# 2. OIDC role for GitHub Actions
cd infra/bootstrap && terraform init && terraform apply
# add the role_arn output as the repo secret AWS_ROLE_ARN

# 3. Infrastructure
cd .. && terraform init && terraform apply

# 4. From now on: git push → build → deploy → health check
```

Tear down with `terraform destroy` from `infra/`.

---

## Challenges & lessons

- **OIDC `Not authorized to perform sts:AssumeRoleWithWebIdentity`**: GitHub now issues `sub` claims with immutable IDs (`repo:Owner@<id>/repo@<id>:ref:...`). I decoded the token in a debug step, updated the trust policy to match, and added `sts:TagSession`. This is also safer, because a re-created repo with the same name can't assume the role.
- **`for_each` unknown at plan/import time** on the ACM validation records: switched to a single, statically addressed record.
- **`CannotPullContainerError`**: Terraform referenced an image tag that hadn't been pushed yet. The pipeline now enforces build-before-deploy.
- **Third-party widgets (YouTube, Reddit) blocked from cloud IPs**: replaced with DevOps RSS feeds and tool releases.
- **Cloudflare domain + Route 53**: delegated the `tm` subdomain via NS records rather than moving the whole domain.

## Security notes

- Tasks only accept traffic from the ALB security group; only 80/443 are public.
- Non-root, distroless runtime image; immutable ECR tags with scan on push.
- No long-lived credentials: OIDC, with the role scoped to this repository's immutable IDs.
- The CI role uses GitHub OIDC and only trusts the main branch and pull requests. It has a least-privilege policy covering only the services this stack uses. IAM access is limited to glance-* roles, and the role is blocked from editing its own permissions.

## Credits

Glance by [glanceapp](https://github.com/glanceapp/glance), licensed under AGPL-3.0. Infrastructure, pipelines and customisation by **Guled Ali**.

### Deploying infra-only changes
The build workflow skips changes that only touch `infra/`, so Deploy won't run on its own.
After merging one, go to GitHub > Actions > Deploy > "Run workflow" and enter the image tag that's currently live.
