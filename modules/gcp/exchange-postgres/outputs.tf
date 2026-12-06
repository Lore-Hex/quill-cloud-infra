output "instance_name" {
  value = google_sql_database_instance.this.name
}

output "connection_name" {
  description = "project:region:instance, the name the Cloud SQL connectors use."
  value       = google_sql_database_instance.this.connection_name
}

output "private_ip_address" {
  description = "The address the control plane connects to, inside the VPC."
  value       = google_sql_database_instance.this.private_ip_address
}

output "database_name" {
  value = google_sql_database.exchange.name
}

output "client_logins" {
  description = "Database user name of each service account, keyed by its email."
  value       = { for email, user in google_sql_user.client : email => user.name }
}
