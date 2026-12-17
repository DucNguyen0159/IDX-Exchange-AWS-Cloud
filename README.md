# IDX Exchange - AWS Cloud Engineer Internship

Work for the IDX Exchange AWS Cloud Engineer internship (2026). The program is a 12-week, SAA-C03-aligned track built around one small Flask application, PropertyLite: deploying it, scaling it, securing it, containerizing it, automating its releases, and monitoring it on AWS.

## Repository layout

```
propertylite/          Flask property API provided by the program (Week 0)
week-01/               Cloud fundamentals and account setup
week-02/               IAM and security foundations (least-privilege policies)
week-03/               EC2 deployment runbook for PropertyLite
week-04/               Storage and database decision guide (S3, EBS, EFS, RDS, DynamoDB)
week-05/               VPC diagram and the path to a private instance
week-06/               ALB + Auto Scaling load-test report (CPU spike and scale-out)
week-07/               Serverless read path: API Gateway → Lambda → DynamoDB (+ SQS/DLQ)
week-08/               Terraform: Week 5 VPC rebuilt as code (plan / apply / destroy + state)
week-09/               Containers: PropertyLite on ECS Fargate (Dockerfile, task def, Terraform)
week-10/               CI/CD: GitHub Actions → ECR/ECS via OIDC (no long-lived AWS keys)
week-11/               Observability: CloudWatch dashboard/alarm, cost check, Well-Architected review
week-12/               Capstone: PropertyLite in one Terraform stack
scripts/
  check_secrets.sh     pre-push safety check
```

A new `week-NN/` folder is added as each week's deliverable is completed.

## Progress

| Week | Topic |
|------|-------|
| [Week 1](week-01/README.md) | Cloud fundamentals and account setup: root MFA, zero-spend budget, IAM admin user, AWS CLI |
| [Week 2](week-02/README.md) | IAM and security foundations: least-privilege S3 policy, low-privilege test user, IAM Access Analyzer, Policy Simulator |
| [Week 3](week-03/runbook.md) | Compute with EC2: PropertyLite deployed with a user data bootstrap script, security groups, EBS snapshot, SSH timeout debugging |
| [Week 4](week-04/decision-guide.md) | Storage and databases: S3 lifecycle rule, RDS MySQL, DynamoDB, and when to use S3, EBS, EFS, RDS, or DynamoDB |
| [Week 5](week-05/README.md) | VPC networking: public and private subnets, bastion host, NAT Gateway, and the path to a private instance |
| [Week 6](week-06/load-test-report.md) | Elastic Load Balancing and Auto Scaling: ALB in front of PropertyLite, self-healing, CPU scale-out |
| [Week 7](week-07/README.md) | Serverless: API Gateway → Lambda → DynamoDB for property lookup, plus SQS with a dead-letter queue |
| [Week 8](week-08/README.md) | Infrastructure as Code: recreate the training VPC with Terraform, and why state / drift matter |
| [Week 9](week-09/README.md) | Containers: Docker image in ECR, PropertyLite on ECS Fargate via Terraform |
| [Week 10](week-10/README.md) | CI/CD: GitHub Actions deploys PropertyLite to ECS using OIDC instead of access keys |
| [Week 11](week-11/README.md) | Observability: CloudWatch dashboard + CPU alarm, Cost Explorer, Well-Architected six-pillar review |
| [Week 12](week-12/README.md) | Capstone: private Fargate tasks, ALB, RDS, Secrets Manager, Actions deploy, CloudWatch, and a timed snapshot restore |

## Running PropertyLite locally

Developed on Ubuntu 22.04 (WSL) with Python 3.10.

The repo holds code only, so the sample data file is not committed. Create `propertylite/rets_property_sample.csv` with the starter rows from Week 0 of the program handbook, or point `PROPERTY_DATA_PATH` at your own copy.

```bash
cd propertylite
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python3 app.py
```

In a second terminal:

```bash
curl http://localhost:8080/health
curl http://localhost:8080/properties
curl http://localhost:8080/properties/R100234
```

## Safety

Credentials, data files (CSV/SQL), Terraform state, and key files are never committed; see `.gitignore`. AWS account IDs are written as `<account-id>` in committed files.

Before pushing, run:

```bash
bash scripts/check_secrets.sh
```
