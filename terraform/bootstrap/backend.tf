terraform {
  backend "s3" {
    bucket         = "pitcrew-tfstate-853095647398"
    key            = "bootstrap/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "pitcrew-tflock"
    encrypt        = true
  }
}
