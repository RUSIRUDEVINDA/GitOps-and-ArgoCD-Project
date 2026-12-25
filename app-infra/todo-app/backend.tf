terraform {
  backend "s3" {
    bucket       = "gitops-project-demo"
    key          = "backend/ToDo-App.tfstate"
    region       = "ap-southeast-2" # must match the bucket's actual region
    encrypt      = true
    use_lockfile = true # native S3 locking (TF >= 1.10); replaces dynamodb_table
  }
}
