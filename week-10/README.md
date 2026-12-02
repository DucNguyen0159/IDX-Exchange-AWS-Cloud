# Week 10 — CI/CD with GitHub Actions + OIDC

Week 9 got PropertyLite onto ECS Fargate: I built the image on my laptop, pushed it to ECR, and Terraform kept one task running. That deploy path still depended on me — every code change meant another local `docker build` / `push` / service update.

Week 10 replaces that laptop step with a pipeline. The same Week 9 stack (`training-cluster` / `property-api-service` / ECR `property-api`) stays the deploy target; a push to `main` now rebuilds, pushes, and forces a new ECS deployment — **without storing AWS access keys in GitHub**.

Workflow file (lives where Actions expects it): [`.github/workflows/deploy.yml`](../.github/workflows/deploy.yml).

```text
git push origin main
        │
        ▼
GitHub Actions  (id-token: write)
        │  OIDC → assume github-actions-deploy-role
        ▼
docker build / push  →  ECR property-api:latest
        │
        ▼
aws ecs update-service --force-new-deployment
        │
        ▼
curl /health  →  {"status":"ok","version":"1.1"}
```

## What I built

| Piece | Setting |
|---|---|
| OIDC provider | `token.actions.githubusercontent.com` (audience `sts.amazonaws.com`) |
| IAM role | `github-actions-deploy-role` |
| Trust | Only this repo can assume the role (see note on immutable `sub` below) |
| Policies (lab) | `AmazonEC2ContainerRegistryPowerUser` + `AmazonECS_FullAccess` |
| GitHub variable | `AWS_ROLE_ARN` = role ARN (keeps account id out of committed YAML) |
| Deploy target | Week 9 stack: `training-cluster` / `property-api-service` |
| App proof | `/health` returns `"version": "1.1"` after the green run |

## Why OIDC instead of access keys in GitHub secrets

| | Long-lived access keys in GitHub Secrets | OIDC → IAM role |
|---|---|---|
| What GitHub stores | `AKIA…` + secret (until you rotate/delete) | Role ARN only (in a variable) — no secret key |
| Lifetime | Keys work until revoked | Temporary session creds from `AssumeRoleWithWebIdentity` |
| If GitHub is breached / secret leaks | Attacker has standing AWS keys | Stolen ARN alone is useless without a valid GitHub OIDC token for this repo |
| Scope | Easy to over-permission a user key | Trust policy pins **this repo**; role policies pin ECR/ECS |
| Rotation | Manual key rotation | Sessions expire on their own |

OIDC is safer because AWS only trusts a **short-lived token** that GitHub issues for a specific workflow run. There is no permanent AWS secret sitting in the repo settings for bots to steal.

## Terms

| Term | Meaning here |
|---|---|
| **CI/CD** | Push triggers build + deploy automatically |
| **OIDC** | GitHub proves identity to AWS; AWS returns temporary credentials |
| **`id-token: write`** | Lets the job request that OIDC token (must be on the **job**, not only the workflow) |
| **Trust policy `sub`** | Subject claim — which repo/ref is allowed to assume the role |
| **Force new deployment** | ECS pulls again even when the tag is still `latest` |

## Prove it

1. Actions → **Deploy PropertyLite to ECS** — run #1 failed on the missing CSV; run #2 went green after the runner creates the sample file:

![GitHub Actions: Deploy PropertyLite to ECS green check on run #2](actions-green-run.png)

2. Live check:

```bash
# resolve task public IP, then:
curl -s "http://$PUBLIC_IP:8080/health"
# {"status":"ok","version":"1.1"}
```

That version marker was not in the Week 9 image — the pipeline shipped new code, not just a no-op redeploy.

## Lab notes (what broke and why)

| Issue | Fix |
|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | This repo uses GitHub’s **immutable** OIDC subject (`repo:User@id/Repo@id:…`). Trust must `StringLike` that prefix, not the handbook’s `repo:User/Repo:*`. Also allow `sts:TagSession`. |
| Trust must use **our** repo name | `DucNguyen0159/IDX-Exchange-AWS-Cloud` (supervisor override vs handbook example) |
| `COPY rets_property_sample.csv` failed in Actions | CSV is gitignored (code-only rule). Workflow recreates the three sample rows on the runner before `docker build`. |
| Account id in YAML | Role ARN lives in GitHub Actions variable `AWS_ROLE_ARN`; ECR registry comes from `amazon-ecr-login` output |

## Cleanup

After Week 10 is done, tear down the Week 9 ECS/VPC stack and ECR (same as Week 9 cleanup). Also remove the deploy role / OIDC provider if you are not reusing them for the capstone.
