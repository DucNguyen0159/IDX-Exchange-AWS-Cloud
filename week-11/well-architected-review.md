# Week 11 — Well-Architected review (capstone-in-progress)

Score against the stack I’m carrying into Week 12: PropertyLite on ECS Fargate (Terraform), ECR, GitHub Actions → OIDC deploy, plus this week’s CloudWatch dashboard/alarm and cost checks. Not a full production system yet — gaps are intentional, with one concrete fix each.

## Operational Excellence

| | |
|---|---|
| **Where I am** | Deploys are automated (Actions + OIDC). Infra for the VPC/ECS path is in Terraform. Dashboard and CPU alarm exist as CLI artifacts (`dashboard.json`). |
| **Gap** | Runbooks and alarm response are still tribal knowledge — no committed “what to do when `high-cpu-property-api` fires” steps, and monitoring was created by hand outside Terraform. |
| **Fix** | Codify dashboard/alarm/SNS in Terraform (or a small script in `week-11/`) and add a short alarm playbook to the Week 12 README (check task health, scale, roll back image). |

## Security

| | |
|---|---|
| **Where I am** | No long-lived AWS keys in GitHub (OIDC). Repo trust scoped to this repo. CSV/SQL/credentials stay out of git. Root MFA and a zero-spend budget from Week 1. |
| **Gap** | ECS security group allows `0.0.0.0/0` on 8080; task gets a public IP. Lab IAM on the deploy role is broad (`AmazonECS_FullAccess` / ECR power user). |
| **Fix** | Capstone: put tasks private behind an ALB/SG that only allows the load balancer; tighten the deploy role to ECR push + `ecs:UpdateService` on named resources. |

## Reliability

| | |
|---|---|
| **Where I am** | ECS service keeps desired count 1 and replaces failed tasks. CI can redeploy on push. Alarm emails when CPU stays hot. |
| **Gap** | Single task, no ALB, no multi-AZ service placement guarantee in front of clients, no automated rollback if a bad image ships under the `latest` tag. |
| **Fix** | Capstone: ALB + desired count ≥ 2 across two AZs; pin image digests or immutable tags in the pipeline and add a health-check gate before “success.” |

## Performance Efficiency

| | |
|---|---|
| **Where I am** | Fargate 256 CPU / 512 MB is enough for PropertyLite’s tiny CSV API. CloudWatch shows real CPU under load so sizing isn’t guesswork. |
| **Gap** | No latency/error metrics or load-test baseline tied to the container path (Week 6 stress was on EC2/ALB). Rightsizing is manual. |
| **Fix** | Add ALB/target-group request metrics (or Container Insights app metrics) and a short load script against `/properties`; rightsize task CPU/memory from those graphs. |

## Cost Optimization

| | |
|---|---|
| **Where I am** | No NAT on the Fargate public-subnet design. Labs torn down when done. Cost Explorer last 7 days ~$0 (Free Tier). Top drivers *if billed*: ECS/Fargate, CloudWatch (Insights), ECR. |
| **Gap** | Container Insights and always-on Fargate still accrue once Free Tier/credits stop; Trusted Advisor Low Utilization EC2 needs a paid Support plan on this account, so rightsizing signals are incomplete. |
| **Fix** | Tear down ECS/ECR/alarms when idle; prefer on-demand Insights only during demos; use Cost Explorer + budgets (already have zero-spend) as the Free Tier rightsizing stand-in. |

## Sustainability

| | |
|---|---|
| **Where I am** | Short-lived lab environments, Fargate (no idle EC2 fleet for the app), teardown habit after weeks. |
| **Gap** | Public `latest` redeploys and leftover monitoring (dashboard/alarm/SNS) can sit unused between weeks and still consume energy/cost. |
| **Fix** | Capstone schedule: destroy non-demo resources evenings/weekends; one region (`us-east-1`); avoid over-provisioned task sizes once metrics exist. |

## Summary

Automation and identity (Weeks 9–10) are ahead of observability-as-code and network least privilege. Week 11 closed the “can I see CPU and get paged?” gap; Week 12 should pull monitoring into Terraform, put the service behind an ALB in private subnets, and treat cost/teardown as part of every apply.
