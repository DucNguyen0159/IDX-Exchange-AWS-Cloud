# Week 12 — practice exams

Two full SAA-C03 practice exams. Each exam is 65 questions in 130 minutes. Passing score is 720 / 1000.

| Exam | Source | Score |
|------|--------|-------|
| 1 | Tutorials Dojo practice set | 780 |
| 2 | Tutorials Dojo practice set | 850 |

## Weak domains

| Domain | Notes |
|--------|-------|
| Secure architectures | Most misses. IAM policy vs resource policy, KMS key use, and when a private S3 bucket still needs encryption at rest. |
| Cost-optimized architectures | Second weak area. S3 storage classes, Reserved vs On-Demand vs Spot, and when a NAT Gateway is worth the cost. |
| Resilient architectures | Stronger. Multi-AZ, Auto Scaling, and RPO/RTO questions mostly went right. |
| High-performing architectures | Stronger. Caching and right-size compute questions were fine after the first exam. |

Exam 2 scored higher after I reviewed the secure and cost misses from exam 1.

## Exam 1 — missed questions

One sentence each on why the right answer was right.

1. An S3 bucket policy that allows public `GetObject` is wrong when the data is private. Use a private bucket and grant access with IAM or a signed URL.
2. Multi-AZ RDS is for high availability in one region. Cross-region disaster recovery needs a read replica or a snapshot copy to another region.
3. An Auto Scaling group scales on a CloudWatch metric. Raising the desired count by hand is not the durable fix when load is expected to stay high.
4. A NAT Gateway is for private subnets that need outbound internet. It is not an inbound path from the internet into those subnets.
5. Security groups are stateful. Network ACLs are not. If you allow inbound traffic with a security group, the return traffic is allowed without an extra rule.
6. Encrypting an S3 object with a customer-managed KMS key means the caller also needs `kms:Decrypt` on that key, not only `s3:GetObject`.
7. Spot Instances can be interrupted. They fit fault-tolerant batch work, not a single database that must stay up.
8. An Application Load Balancer spreads HTTP traffic. A Network Load Balancer is for TCP/UDP when you need very low latency or static IPs.
9. S3 Standard-IA and Glacier save money for data that is rarely read. Moving hot objects there raises request and retrieval cost.
10. IAM roles for EC2 or ECS tasks give temporary credentials. Long-lived access keys in the image or in an env file are the wrong pattern.

## Exam 2 — missed questions

1. A VPC endpoint for S3 keeps traffic inside AWS. A NAT Gateway also reaches S3, but it costs more and still uses the public S3 endpoint path.
2. CloudFront can cache static content at the edge. Putting the same files only in one region S3 bucket does not cut latency for distant users by itself.
3. Read replicas help read-heavy workloads. They do not replace Multi-AZ for automatic failover of the primary writer.
4. An SQS dead-letter queue holds messages that fail processing. Deleting the message on the first failure loses the chance to debug it.
5. Least privilege means the role may do only what the task needs. Attaching `AdministratorAccess` to an ECS task execution role is broader than needed.
6. EBS snapshots are incremental and regional. Copy the snapshot to another region before you can restore a volume there.

## What to review next

- IAM trust policies vs permissions policies, especially OIDC and ECS task roles.
- When to pick ALB, NLB, or Gateway Load Balancer.
- RPO and RTO language on backup, Multi-AZ, and cross-region restore questions.
- Cost tradeoffs for NAT Gateway, VPC endpoints, and S3 storage classes.
