provider "aws" {
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

# Part 2 is the network. Part 3 adds RDS and the secret.
# Part 5 adds the load balancer and ECS. Part 7 adds the dashboard and alarm.
# Two public subnets and two private subnets, one in each Availability Zone.
# single_nat_gateway: one NAT in the first public subnet, shared by both private subnets.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "capstone-vpc"
  cidr = "10.1.0.0/16"

  azs             = ["us-east-1a", "us-east-1b"]
  public_subnets  = ["10.1.1.0/24", "10.1.2.0/24"]
  private_subnets = ["10.1.101.0/24", "10.1.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true
}

# A security group is the firewall on one hop. Rules are separate resources so the
# three groups can refer to each other without a cycle.

resource "aws_security_group" "alb" {
  name        = "capstone-alb-sg"
  description = "Public entry to the load balancer"
  vpc_id      = module.vpc.vpc_id
}

resource "aws_security_group" "ecs" {
  name        = "capstone-ecs-sg"
  description = "PropertyLite tasks, reachable only from the load balancer"
  vpc_id      = module.vpc.vpc_id
}

resource "aws_security_group" "rds" {
  name        = "capstone-rds-sg"
  description = "MySQL, reachable only from the tasks"
  vpc_id      = module.vpc.vpc_id
}

# Internet -> ALB, port 80.
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

# ALB -> tasks, port 8080. Source is the ALB security group, not the internet.
resource "aws_vpc_security_group_ingress_rule" "ecs_from_alb" {
  security_group_id            = aws_security_group.ecs.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
}

# Tasks -> RDS, port 3306.
resource "aws_vpc_security_group_ingress_rule" "rds_from_ecs" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = aws_security_group.ecs.id
  from_port                    = 3306
  to_port                      = 3306
  ip_protocol                  = "tcp"
}

# ALB must be allowed to open 8080 toward the tasks.
resource "aws_vpc_security_group_egress_rule" "alb_to_ecs" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.ecs.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
}

# Tasks pull the image and call Secrets Manager / CloudWatch over HTTPS, via the NAT Gateway.
resource "aws_vpc_security_group_egress_rule" "ecs_https" {
  security_group_id = aws_security_group.ecs.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# Tasks open SQL to RDS.
resource "aws_vpc_security_group_egress_rule" "ecs_to_rds" {
  security_group_id            = aws_security_group.ecs.id
  referenced_security_group_id = aws_security_group.rds.id
  from_port                    = 3306
  to_port                      = 3306
  ip_protocol                  = "tcp"
}

# Part 3 — MySQL in the private subnets. The password is generated here and stored
# in Secrets Manager. It is not written in this file. Terraform state holds it locally
# and state is gitignored.

resource "random_password" "db" {
  length  = 20
  special = false
}

resource "aws_secretsmanager_secret" "db" {
  name = "capstone/propertylite-db"
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = "propertylite"
    password = random_password.db.result
    dbname   = "propertylite"
  })
}

# RDS requires a subnet group in at least two Availability Zones, even for one instance.
resource "aws_db_subnet_group" "propertylite" {
  name       = "capstone-db"
  subnet_ids = module.vpc.private_subnets
}

resource "aws_db_instance" "propertylite" {
  identifier     = "capstone-db"
  engine         = "mysql"
  engine_version = "8.4"
  instance_class = "db.t4g.micro"
  allocated_storage = 20

  db_name  = "propertylite"
  username = "propertylite"
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.propertylite.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period = 1
  skip_final_snapshot     = true
}

# Part 5 — one load balancer in the public subnets, two Fargate tasks in the private subnets.
# Tasks have no public IP. They reach ECR and Secrets Manager through the NAT Gateway.

locals {
  ecr_image = "${data.aws_caller_identity.current.account_id}.dkr.ecr.us-east-1.amazonaws.com/property-api:latest"
}

resource "aws_ecs_cluster" "capstone" {
  name = "capstone-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_cloudwatch_log_group" "property_api" {
  name              = "/ecs/property-api"
  retention_in_days = 7
}

resource "aws_iam_role" "ecs_execution" {
  name = "capstone-ecs-execution-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# The execution role injects the secret when the task starts. The password is not in the task definition.
resource "aws_iam_role_policy" "ecs_execution_secret" {
  name = "read-db-secret"
  role = aws_iam_role.ecs_execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = aws_secretsmanager_secret.db.arn
    }]
  })
}

resource "aws_ecs_task_definition" "property_api" {
  family                   = "property-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn

  container_definitions = jsonencode([{
    name      = "property-api"
    image     = local.ecr_image
    essential = true
    portMappings = [{
      containerPort = 8080
      hostPort      = 8080
      protocol      = "tcp"
    }]
    environment = [
      { name = "DB_HOST", value = aws_db_instance.propertylite.address }
    ]
    secrets = [
      { name = "DB_USER", valueFrom = "${aws_secretsmanager_secret.db.arn}:username::" },
      { name = "DB_PASSWORD", valueFrom = "${aws_secretsmanager_secret.db.arn}:password::" },
      { name = "DB_NAME", valueFrom = "${aws_secretsmanager_secret.db.arn}:dbname::" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.property_api.name
        awslogs-region        = "us-east-1"
        awslogs-stream-prefix = "ecs"
      }
    }
  }])
}

resource "aws_lb" "app" {
  name               = "capstone-alb"
  load_balancer_type = "application"
  subnets            = module.vpc.public_subnets
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "app" {
  name        = "capstone-property-api"
  port        = 8080
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = module.vpc.vpc_id

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

resource "aws_ecs_service" "property_api" {
  name            = "property-api-service"
  cluster         = aws_ecs_cluster.capstone.id
  task_definition = aws_ecs_task_definition.property_api.arn
  desired_count   = 2
  launch_type     = "FARGATE"

  # Both tasks are new, so give them time to open the database before the load balancer judges them.
  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = module.vpc.private_subnets
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "property-api"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener.http]
}

output "alb_dns_name" {
  value = aws_lb.app.dns_name
}

# Part 7 — dashboard and alarm for this service. The inbox address lives in
# terraform.tfvars, which is gitignored.

variable "alert_email" {
  description = "Email address that receives the CPU alarm."
  type        = string
}

resource "aws_sns_topic" "alerts" {
  name = "capstone-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_dashboard" "capstone" {
  dashboard_name = "capstone-dashboard"
  dashboard_body = jsonencode({
    widgets = [{
      type = "metric"
      properties = {
        metrics = [["AWS/ECS", "CPUUtilization", "ServiceName", "property-api-service", "ClusterName", "capstone-cluster"]]
        period  = 60
        stat    = "Average"
        region  = "us-east-1"
        title   = "ECS CPU Utilization"
      }
    }]
  })
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "high-cpu-property-api"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 60
  statistic           = "Average"
  threshold           = 70
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    ServiceName = aws_ecs_service.property_api.name
    ClusterName = aws_ecs_cluster.capstone.name
  }
}
