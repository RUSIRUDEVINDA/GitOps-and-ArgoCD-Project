variable "REGION" {
  description = "AWS region to deploy into. Org SCP p-8156fq11 only allows ap-southeast-2."
  type        = string
  default     = "ap-southeast-2"

  validation {
    condition     = contains(["ap-southeast-2"], var.REGION)
    error_message = "REGION must be ap-southeast-2 - other regions are denied by the organization SCP."
  }
}
variable "EKS_VERSION" {
  description = "Kubernetes version for the EKS control plane and node group. Keep on a STANDARD_SUPPORT version (check: aws eks describe-cluster-versions)."
  type        = string
  default     = "1.36"
}

variable "PROJECT_NAME" {}
variable "VPC_CIDR" {}
variable "PUB_SUB1_CIDR" {}
variable "PUB_SUB2_CIDR" {}
variable "PRI_SUB3_CIDR" {}
variable "PRI_SUB4_CIDR" {}