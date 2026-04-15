output "instance_public_ip" {
  value = aws_instance.app.public_ip
}

output "database_endpoint" {
  value = aws_db_instance.main.address
}

output "artifacts_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}

