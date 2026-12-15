# aws-multi-region-ecs-terraform

A multi-region container platform on AWS, written in Terraform. It runs a small API on ECS Fargate in two regions behind ALBs, with Route 53 health-checked failover and a GitHub Actions pipeline that authenticates to AWS through OIDC (no long-lived keys).

> Reference implementation. Account IDs, domains and CIDR ranges are examples.

## Architecture
```
            Route 53  api.example.com  (failover records + health check)
                 |  PRIMARY                          |  SECONDARY
        us-east-1                              us-west-2
   ALB (ACM TLS) -> ECS Fargate service    ALB (ACM TLS) -> ECS Fargate service
   VPC 10.10.0.0/16 (public + private)     VPC 10.20.0.0/16 (public + private)
                 \_______ ECR (cross-region replication) _______/
```

## What it covers
- Reusable modules `network`, `alb` and `ecs-service`, composed once per region with provider aliases
- Remote state in S3 with DynamoDB locking
- ECS Fargate in private subnets; the service security group only accepts traffic from its ALB
- Separate task execution role and task role, secrets pulled from SSM Parameter Store
- ACM certificates with DNS validation in each region, TLS 1.3 policy on the ALB, HTTP redirected to HTTPS
- Route 53 health check on the primary ALB and failover to the secondary region
- Rolling deploys with the ECS deployment circuit breaker and automatic rollback
- GitHub Actions: `fmt`, `validate`, `tflint` and `plan` on every PR; `apply` of the saved plan on merge, gated by a `production` environment approval

## Layout
```
modules/
  network/       VPC, public + private subnets, NAT (terraform-aws-modules/vpc)
  alb/           ALB, listeners, target group, security group
  ecs-service/   cluster, task definition, IAM roles, service, log group
envs/prod/
  main.tf        both regions + Route 53 failover
  cert/          ACM certificate with DNS validation
app/             small Node.js API with /health, and its Dockerfile
.github/workflows/terraform.yml
```

## Run it
```bash
cd envs/prod
cp terraform.tfvars.example terraform.tfvars   # set domain, image tag, ECR URL
terraform init
terraform plan -out tfplan
terraform apply tfplan
curl https://api.example.com/health
```
Tear down with `terraform destroy` to avoid NAT gateway and ALB costs.

## Design notes
- **One state for both regions.** Keeping both regions in one plan makes the failover records and both ALBs change together. A larger setup would split state per region so one region's apply can't block the other.
- **Secondary runs warm, not hot.** It runs one task instead of two, which keeps cost down while still being able to take traffic straight away.
- **Health check targets the ALB, not the record.** Route 53 checks `/health` on the primary ALB directly, so failover depends on the app actually answering, not just on DNS.
- **Single NAT gateway per region** to save cost; production would use one per AZ.
