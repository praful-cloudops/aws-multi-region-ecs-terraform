locals {
  name = "orders-api-prod"
  fqdn = "${var.api_subdomain}.${var.domain_name}"

  tags = {
    Project     = "multi-region-ecs"
    Environment = "prod"
    ManagedBy   = "terraform"
  }

  # ECR cross-region replication keeps the same repo name in the secondary region
  secondary_image = replace(var.ecr_repository_url, var.primary_region, var.secondary_region)
}

data "aws_route53_zone" "this" {
  provider = aws.primary
  name     = var.domain_name
}

data "aws_availability_zones" "primary" {
  provider = aws.primary
  state    = "available"
}

data "aws_availability_zones" "secondary" {
  provider = aws.secondary
  state    = "available"
}

# ---------- primary region ----------

module "network_primary" {
  source    = "../../modules/network"
  providers = { aws = aws.primary }

  name = "${local.name}-${var.primary_region}"
  cidr = "10.10.0.0/16"
  azs  = slice(data.aws_availability_zones.primary.names, 0, 2)
}

module "cert_primary" {
  source    = "./cert"
  providers = { aws = aws.primary }

  fqdn    = local.fqdn
  zone_id = data.aws_route53_zone.this.zone_id
}

module "alb_primary" {
  source    = "../../modules/alb"
  providers = { aws = aws.primary }

  name            = "${local.name}-use1"
  vpc_id          = module.network_primary.vpc_id
  subnet_ids      = module.network_primary.public_subnet_ids
  certificate_arn = module.cert_primary.arn
}

module "service_primary" {
  source    = "../../modules/ecs-service"
  providers = { aws = aws.primary }

  name                  = local.name
  vpc_id                = module.network_primary.vpc_id
  subnet_ids            = module.network_primary.private_subnet_ids
  alb_security_group_id = module.alb_primary.security_group_id
  target_group_arn      = module.alb_primary.target_group_arn
  image                 = "${var.ecr_repository_url}:${var.image_tag}"
}

# ---------- secondary region ----------

module "network_secondary" {
  source    = "../../modules/network"
  providers = { aws = aws.secondary }

  name = "${local.name}-${var.secondary_region}"
  cidr = "10.20.0.0/16"
  azs  = slice(data.aws_availability_zones.secondary.names, 0, 2)
}

module "cert_secondary" {
  source    = "./cert"
  providers = { aws = aws.secondary }

  fqdn    = local.fqdn
  zone_id = data.aws_route53_zone.this.zone_id
}

module "alb_secondary" {
  source    = "../../modules/alb"
  providers = { aws = aws.secondary }

  name            = "${local.name}-usw2"
  vpc_id          = module.network_secondary.vpc_id
  subnet_ids      = module.network_secondary.public_subnet_ids
  certificate_arn = module.cert_secondary.arn
}

module "service_secondary" {
  source    = "../../modules/ecs-service"
  providers = { aws = aws.secondary }

  name                  = local.name
  vpc_id                = module.network_secondary.vpc_id
  subnet_ids            = module.network_secondary.private_subnet_ids
  alb_security_group_id = module.alb_secondary.security_group_id
  target_group_arn      = module.alb_secondary.target_group_arn
  image                 = "${local.secondary_image}:${var.image_tag}"
  desired_count         = 1
}

# ---------- DNS failover ----------

resource "aws_route53_health_check" "primary" {
  provider          = aws.primary
  fqdn              = module.alb_primary.dns_name
  port              = 443
  type              = "HTTPS"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30
}

resource "aws_route53_record" "primary" {
  provider        = aws.primary
  zone_id         = data.aws_route53_zone.this.zone_id
  name            = local.fqdn
  type            = "A"
  set_identifier  = "primary"
  health_check_id = aws_route53_health_check.primary.id

  failover_routing_policy {
    type = "PRIMARY"
  }

  alias {
    name                   = module.alb_primary.dns_name
    zone_id                = module.alb_primary.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "secondary" {
  provider       = aws.primary
  zone_id        = data.aws_route53_zone.this.zone_id
  name           = local.fqdn
  type           = "A"
  set_identifier = "secondary"

  failover_routing_policy {
    type = "SECONDARY"
  }

  alias {
    name                   = module.alb_secondary.dns_name
    zone_id                = module.alb_secondary.zone_id
    evaluate_target_health = true
  }
}
