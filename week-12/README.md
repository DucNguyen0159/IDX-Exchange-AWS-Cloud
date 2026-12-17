# Week 12 — Capstone

PropertyLite in one Terraform stack: private tasks behind a load balancer, RDS instead of the CSV, deploys only from GitHub Actions. Diagram: [architecture.md](architecture.md). Practice exams: [practice-exams.md](practice-exams.md).

## Talk order

1. Visitor path: browser, load balancer, private task, RDS.
2. Why the task is private: subnets, security groups, three ports.
3. How the task still reaches AWS: NAT Gateway.
4. Deploy path: push, Actions, OIDC, ECR, new ECS deployment.
5. Depth item: Secrets Manager holds the RDS password.
6. Depth item: snapshot, break a row, restore, say the elapsed time.
7. CloudWatch dashboard and alarm.
8. One live `git push` while recording. Tear down after the recording.

## Request path

| Service | Full name | Usage |
|---|---|---|
| VPC | Virtual Private Cloud | My private network in `us-east-1`. Everything below sits inside it. |
| Public subnet | — | Has a route to the internet gateway. The load balancer and the NAT Gateway live here. |
| Private subnet | — | No public IP and no inbound route from the internet. Tasks and RDS live here. |
| IGW | Internet Gateway | Door between the VPC and the internet. |
| ALB | Application Load Balancer | The only public door. Visitors hit port 80. It forwards to healthy tasks. |
| Target group | — | The ALB's list of tasks. A task is in the group only while its health check passes. |
| ECS | Elastic Container Service | Keeps the PropertyLite containers running. |
| Fargate | — | ECS launch type. AWS runs the host, so I do not patch an EC2 instance for the app. |
| Task definition | — | Recipe: image, CPU, memory, port 8080, and the secret to inject. |
| Service | — | Keeps the desired number of tasks running and replaces them on a new deploy. |
| RDS | Relational Database Service | Managed MySQL. Holds the property rows. |
| `load_properties()` | — | The one app change. It queries RDS instead of reading the CSV. |

## Ports and security groups

A security group is a firewall on a resource. It is not an IAM policy. Inbound is who may connect. The source should be another security group, not the whole internet, except for the load balancer.

| Service | Full name | Usage |
|---|---|---|
| SG | Security group | ALB group, task group, and database group. Each allows one hop. |
| 80 | HTTP | Internet to the ALB. |
| 8080 | App port | ALB to the task, and only from the ALB security group. |
| 3306 | MySQL | Task to RDS, and only from the task security group. |
| 443 | HTTPS | Task outbound through the NAT Gateway to ECR, Secrets Manager, and CloudWatch. |

There is no inbound rule from the internet to a task or to RDS.

## Outbound from private tasks

| Service | Full name | Usage |
|---|---|---|
| NAT | NAT Gateway | Sits in a public subnet. Private tasks use it to call AWS. Callers on the internet still cannot open a connection to the tasks. |
| ECR | Elastic Container Registry | Private Docker registry. Stores the `property-api` image. |
| Image | — | Frozen filesystem plus the start command. ECS pulls it from ECR. |

## Deploy path

| Service | Full name | Usage |
|---|---|---|
| Pipeline | GitHub Actions workflow | A push to `main` builds the image, pushes it to ECR, and forces ECS to start new tasks. I do not deploy by clicking. |
| OIDC | OpenID Connect | GitHub proves which workflow is running. AWS returns temporary credentials. |
| Trust policy | IAM role trust policy | Who may assume the role: this repo's GitHub workflow, not the public. |
| Permissions policy | IAM identity policy | What the role may do after that: push to ECR and update the ECS service. |
| Role | IAM role | `github-actions-deploy-role`. GitHub stores the role ARN, not an access key. |
| Force new deployment | `ecs update-service --force-new-deployment` | ECS pulls the image again even when the tag is still `latest`. |

IAM users, groups, and Access Analyzer were Week 2. This diagram uses a role. A user is a person. A role is what a workflow or a task assumes.

## Secrets (depth item)

| Service | Full name | Usage |
|---|---|---|
| Secrets Manager | AWS Secrets Manager | Holds the RDS username and password. |
| Execution role | ECS task execution role | Pulls the image and injects the secret when the task starts. The app sees an environment variable. |
| Task role | ECS task role | What the running app could use to call AWS. PropertyLite does not need one for this lab. |
| Injected secret | Task definition `secrets` | The password is not in the image, not in git, and not in a Terraform variable. |

On camera: open the secret, show the name, leave the value hidden.

## Backup (depth item)

| Service | Full name | Usage |
|---|---|---|
| Snapshot | RDS DB snapshot | A copy of the database taken before the drill. |
| Restore | Restore DB instance from snapshot | Creates a new database from that copy. It does not overwrite the original in place. |
| Elapsed time | — | 9 minutes 5 seconds. Clock time from the restore call until listing R100236 was readable on the new database. |

On camera: show the screenshots and that number. A live restore usually takes longer than the recording.

## CloudWatch

| Service | Full name | Usage |
|---|---|---|
| Metric | `CPUUtilization` | CPU of the ECS service. |
| Dashboard | CloudWatch dashboard | One graph of that metric. |
| Alarm | CloudWatch alarm | Fires when CPU stays over the threshold for two periods. |
| Container Insights | ECS cluster setting | Turns on richer ECS metrics. Off by default. |
| SNS | Simple Notification Service | Sends the alarm email after I confirm the subscription. |

## Terraform and the CLI

Terraform is the tool that builds this stack from files. I describe the VPC, load balancer, ECS service, RDS, secret, and alarm in config. Terraform calls AWS and creates those resources so they match the files. The state file is its memory of the IDs it already created, so the next run only changes the difference. `plan` previews that difference, `apply` makes it, and `destroy` deletes everything that state tracks. The AWS CLI is how I ask AWS a question after that, such as whether the service is running or a snapshot is ready. The console is where I look when I take a screenshot. I do not click this stack into existence.

| Service | Full name | Usage |
|---|---|---|
| Terraform | HashiCorp Terraform | Turns the Week 12 config into real AWS resources and updates them when the files change. |
| HCL | HashiCorp Configuration Language | The language those files are written in. A `resource` block is one AWS object. |
| State | `terraform.tfstate` | Maps each block to the live resource ID. Stays on my machine and is gitignored. |
| Plan | `terraform plan` | Shows what apply would add, change, or destroy. Nothing is created yet. |
| AWS CLI | AWS Command Line Interface | One-off reads and checks. It does not build this stack. |
| Console | AWS Management Console | Screenshots of the resources Terraform already created. |

Commands I may run on camera:

```bash
terraform apply                              # create or update AWS so it matches the config
git push origin main                         # start the pipeline: build the image, push it, deploy
curl http://<alb-dns>/health                 # task is up; returns status ok
curl http://<alb-dns>/properties             # property rows are coming from RDS, not the CSV
terraform destroy                            # delete the stack after the recording stops
```
