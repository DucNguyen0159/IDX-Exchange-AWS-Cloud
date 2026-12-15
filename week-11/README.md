# Week 11 — Observability, Well-Architected & Cost

Week 10 automated releases: a push to `main` rebuilds PropertyLite, pushes to ECR, and forces a new ECS deployment via OIDC. That pipeline proves *code can ship* — it does not prove *I notice when the service is sick or expensive*.

Week 11 adds eyes and a scorecard on the same Week 9/10 target (`training-cluster` / `property-api-service`). CloudWatch dashboard + CPU alarm → SNS email when load spikes; Cost Explorer / Trusted Advisor for spend; then a Well-Architected review of the stack heading into the Week 12 capstone.

```text
Week 10 pipeline ships image → ECS
        │
        ▼
CloudWatch  CPUUtilization  (Container Insights on)
        │  dashboard: training-dashboard
        │  alarm: high-cpu-property-api (>70%, 2×60s)
        ▼
SNS  training-alerts  →  email ALARM
        │
        ▼
Cost Explorer + Trusted Advisor (rightsizing lens)
        │
        ▼
well-architected-review.md  (six pillars)
```

## What I built

| Piece | Setting |
|---|---|
| Dashboard JSON | [`dashboard.json`](dashboard.json) → `training-dashboard` |
| Metric | `AWS/ECS` `CPUUtilization` on `property-api-service` / `training-cluster` |
| Alarm | `high-cpu-property-api` — Average > 70%, 2 periods of 60s |
| SNS | Topic `training-alerts`, email subscription confirmed |
| Container Insights | Enabled on `training-cluster` (Terraform cluster setting) |
| Cost check | Cost Explorer last 7 days, group by Service |
| Rightsizing | Trusted Advisor → Cost optimization (Free Tier / Basic Support limits) |
| Deliverable | [`well-architected-review.md`](well-architected-review.md) |

## Terms

| Term | Usage here | Why use it |
|---|---|---|
| **CloudWatch metric** | `CPUUtilization` samples for the ECS service | Numbers you can graph and alarm on without SSH |
| **Dashboard** | `training-dashboard` from `dashboard.json` via CLI | One place to see whether the service is healthy over time |
| **Alarm** | `high-cpu-property-api` when CPU stays above 70% | Turns “maybe busy” into a state change you can act on |
| **SNS** | `training-alerts` email on ALARM | Human notification without polling the console |
| **Container Insights** | Cluster setting on `training-cluster` | Makes ECS emit the richer metrics dashboards expect (off by default) |
| **Cost Explorer** | Last 7 days, group by Service | Names what is (or would be) driving the bill |
| **Trusted Advisor** | Cost optimization / Low Utilization EC2 check | Flags idle capacity — limited on Basic Support |
| **Well-Architected** | Six-pillar review in [`well-architected-review.md`](well-architected-review.md) | Structured gaps before the capstone, not vibes |

## Prove it

1. `aws cloudwatch describe-alarms --alarm-names high-cpu-property-api` reached **OK**, then **ALARM** after load (CPU ~99% for two periods).
2. SNS delivered **ALARM: "high-cpu-property-api"** email after the state change.
3. Cost Explorer showed ~$0 (Free Tier + prior teardown); top drivers *this week if billed*: ECS/Fargate, CloudWatch, ECR.
4. Trusted Advisor Cost optimization lists Low Utilization EC2, but opening full check detail needs a paid Support plan — noted in the review; no EC2 running to flag.

## Lab notes

| Issue | Fix |
|---|---|
| Week 9/10 stack was torn down | Recreated ECR image + `terraform apply` in `week-09/` before metrics existed |
| Dashboard “No data” risk | Enabled Container Insights on the cluster in Terraform |
| Plain HTTP curls only ~40% CPU | Fargate has no shell for Week 6 `stress`; temporary `/stress` burn route to prove the alarm |
| Alarm stuck on old evaluation once | Recreated the alarm; next high-CPU window flipped OK → ALARM and fired SNS |
| Trusted Advisor Low Utilization EC2 | Basic Support shows the upgrade banner for full Cost checks — do not pay; document the limit |

## Cleanup

```bash
# monitoring
aws cloudwatch delete-alarms --alarm-names high-cpu-property-api
aws cloudwatch delete-dashboards --dashboard-names training-dashboard
# SNS (unsubscribe/delete topic after lab)
aws sns list-subscriptions-by-topic --topic-arn <topic-arn>
aws sns unsubscribe --subscription-arn <subscription-arn>
aws sns delete-topic --topic-arn <topic-arn>

# compute (same as Week 9)
cd week-09 && terraform destroy   # type yes
aws ecr delete-repository --repository-name property-api --force
```

Keep the Week 10 OIDC role if you will reuse it for the capstone.
