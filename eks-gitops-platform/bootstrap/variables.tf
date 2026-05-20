variable "aws_region" {
  description = "AWS region for state infrastructure"
  type        = string
  default     = "us-west-2"
}

variable "state_bucket_name" {
  description = "S3 bucket name for Terraform state — must be globally unique"
  type        = string
  default     = "eks-gitops-tfstate"
}

variable "lock_table_name" {
  description = "DynamoDB table name for state locking"
  type        = string
  default     = "eks-gitops-tfstate-lock"
}
