# Week 12 — Architecture

Final PropertyLite stack before any `terraform apply`. Two flows share one VPC: a visitor reads properties through the load balancer, and a push to `main` ships a new image.

```mermaid
flowchart TB
  visitor["Browser<br/>opens the public URL"]
  push["git push main<br/>the only way code ships"]

  actions["GitHub Actions<br/>build the image and force a new deployment"]
  oidc["IAM role via OIDC<br/>temporary AWS credentials, no access keys"]
  ecr["ECR<br/>stores the PropertyLite image"]

  subgraph vpc ["VPC"]
    igw["Internet Gateway<br/>path between the VPC and the internet"]
    subgraph public ["Public subnets"]
      alb["Application Load Balancer<br/>only public door, port 80"]
      nat["NAT Gateway<br/>lets private tasks call AWS without a public IP"]
    end
    subgraph private ["Private subnets"]
      ecs["ECS Fargate<br/>runs PropertyLite on port 8080"]
      rds["RDS MySQL<br/>property rows, replaces the CSV"]
    end
  end

  secrets["Secrets Manager<br/>holds the RDS password"]
  cw["CloudWatch<br/>CPU dashboard and alarm"]
  sns["SNS<br/>emails when the alarm fires"]

  visitor --> alb
  alb -->|"port 8080, only from the ALB"| ecs
  ecs -->|"SQL on 3306, only from the tasks"| rds
  ecs -->|"read password at start"| secrets
  ecs -->|"pull image through NAT"| nat
  nat --> igw
  alb --> igw

  push --> actions --> oidc --> ecr
  actions -->|"update service"| ecs
  ecr -->|"image pull"| ecs
  ecs --> cw --> sns
```

## What each box does

| Box | Job on this diagram |
|---|---|
| **Browser** | Calls the public URL. It never reaches a task or the database directly. |
| **Application Load Balancer** | Sits in the public subnets. Forwards port 80 to healthy tasks on 8080. |
| **ECS Fargate** | Runs the PropertyLite container in the private subnets. Serves `/health` and `/properties`. |
| **RDS MySQL** | Holds the property rows. `load_properties()` queries this instead of `rets_property_sample.csv`. |
| **Secrets Manager** | Stores the RDS master password. The task reads it when it starts. The password is not in Terraform or the image. |
| **NAT Gateway** | Gives private tasks a way out to ECR, Secrets Manager, and CloudWatch. Inbound traffic from the internet still cannot hit the tasks. |
| **Internet Gateway** | Attaches the VPC to the internet. The load balancer and the NAT Gateway both use it. |
| **Public subnets** | Home for the load balancer and the NAT Gateway. |
| **Private subnets** | Home for the tasks and RDS. No public IPs. |
| **git push main** | Starts a deploy. Console edits are not part of the path. |
| **GitHub Actions** | Builds the image, pushes it to ECR, and forces ECS to pull the new revision. |
| **IAM role via OIDC** | Lets that workflow assume `github-actions-deploy-role` for one run. GitHub stores the role ARN, not an access key. |
| **ECR** | Private registry for the `property-api` image. |
| **CloudWatch** | Graphs ECS CPU and raises `high-cpu-property-api` when it stays high. |
| **SNS** | Sends the alarm email. |

## Who can talk to whom

| From | To | Rule |
|---|---|---|
| Internet | ALB | Port 80 |
| ALB | ECS tasks | Port 8080, source is the ALB security group |
| ECS tasks | RDS | Port 3306, source is the task security group |
| Internet | ECS tasks or RDS | No inbound path |
