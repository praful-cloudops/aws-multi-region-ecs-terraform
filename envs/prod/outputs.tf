output "api_url" {
  value = "https://${local.fqdn}"
}

output "primary_alb" {
  value = module.alb_primary.dns_name
}

output "secondary_alb" {
  value = module.alb_secondary.dns_name
}
