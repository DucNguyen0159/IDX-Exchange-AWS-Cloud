# Week 9 — Containers & Orchestration (ECS Fargate)

I packaged the same PropertyLite app from Weeks 0/3 into a Docker image, pushed it to ECR, and ran it on **ECS Fargate** with Terraform. No EC2 user data, no OS to patch — the task pulls the image and listens on port 8080.

```text
Laptop
  │  docker build / push
  ▼
ECR  property-api:latest
  │
  ▼
ECS Fargate  training-cluster / property-api-service
  │  public IP :8080
  ▼
curl /health  →  {"status":"ok"}
```

## What I built

| Piece | Name / setting |
|---|---|
| Dockerfile | [`Dockerfile`](Dockerfile) (also lives under `propertylite/` for the build context) |
| ECR | `property-api` |
| Image | `<account-id>.dkr.ecr.us-east-1.amazonaws.com/property-api:latest` |
| VPC | `training-vpc-tf` (`10.1.0.0/16`), public subnets, **no NAT** (task has `assign_public_ip = true`) |
| Security group | `property-api-ecs-sg` — inbound TCP **8080** from anywhere |
| Cluster | `training-cluster` |
| Task definition | `property-api` — Fargate, 256 CPU / 512 MB, port 8080 — see [`task-definition.json`](task-definition.json) |
| Service | `property-api-service` — Desired 1, Fargate, public subnets |
| Execution role | `ecs-task-execution-role` + `AmazonECSTaskExecutionRolePolicy` (pull from ECR) |

Terraform is in [`main.tf`](main.tf). Account id for the image URI comes from `data.aws_caller_identity` so nothing sensitive is hardcoded.

## Terms

| Term | What it means here |
|---|---|
| **Image** | Frozen filesystem + start command (`python3 app.py`) |
| **ECR** | Private registry in my account that stores `property-api` |
| **ECS** | Schedules and keeps containers running |
| **Fargate** | Launch type where AWS runs the host — I don't manage EC2 for the app |
| **Task definition** | Recipe: image, CPU/memory, ports, execution role |
| **Service** | Keep `desired_count` tasks running and replace them if they stop |

## Console vs this lab

| | Weeks 3 / 6 | Week 9 |
|---|---|---|
| Where the app runs | EC2 (user data / ASG) | Container on Fargate |
| How I ship code | SSH / new AMI / new launch template | Build image → push ECR → new task |
| OS patching | My job on the instance | AWS's job under Fargate |
| How I proved it | `curl` instance or ALB | `curl` task public IP `:8080/health` |

## Prove it

After `terraform apply`:

```bash
aws ecs describe-services --cluster training-cluster --services property-api-service \
  --query 'services[0].runningCount' --output text
# 1

# Resolve the task public IP, then:
curl -s "http://$PUBLIC_IP:8080/health"
# {"status":"ok"}
```

Same health JSON as Week 0 on localhost and Week 3/6 on EC2/ALB — now from a container.

Screenshots (account ID redacted):

- ![ECS task RUNNING](ecs-task-running.png) — ECS console: `training-cluster`, task **Running**, `property-api:1`  
- ![curl /health ok](curl-health-ok.png) — live `curl` → `{"status":"ok"}`

## Notes from the lab

- Newer Docker required `COPY … ./` (trailing slash) when copying multiple files.
- Without a security group opening **8080**, the task can be running but curl times out — handbook snippet omits the SG; I added one.
- NAT was unnecessary this week because the service uses public subnets + `assign_public_ip = true`.

## Cleanup (after Week 10 if this stack is reused)

```bash
cd week-09
terraform destroy   # type yes
aws ecr delete-repository --repository-name property-api --force
```

I left the stack running for Week 10 CI/CD (push image → force ECS deployment).
