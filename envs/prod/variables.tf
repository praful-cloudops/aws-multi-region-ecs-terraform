variable "primary_region" {
  type    = string
  default = "us-east-1"
}

variable "secondary_region" {
  type    = string
  default = "us-west-2"
}

variable "domain_name" {
  description = "Hosted zone name, e.g. example.com"
  type        = string
}

variable "api_subdomain" {
  type    = string
  default = "api"
}

variable "image_tag" {
  type = string
}

variable "ecr_repository_url" {
  description = "ECR repo URL in the primary region (replicated to the secondary)"
  type        = string
}
