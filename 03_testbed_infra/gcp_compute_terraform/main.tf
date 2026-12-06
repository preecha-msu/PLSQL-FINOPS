# PLSQL-FINOPS Phase 6 Reproducible Google Cloud Testbed (8-vCPU & Full 15k-IOPS Parity)
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

variable "project_id" {
  description = "Target Google Cloud Project ID"
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "Researcher public IPv4/32 CIDR allowed to SSH into the benchmark VM"
  type        = string
}

variable "region" {
  description = "GCP region for Cloud Storage lake and networking"
  type        = string
  default     = "asia-southeast1"
}

variable "zone" {
  description = "GCP zone for n2-standard-8 benchmark VM"
  type        = string
  default     = "asia-southeast1-b"
}

variable "auto_stop_mins" {
  description = "Failsafe auto-shutdown timer in minutes to cap maximum billing exposure"
  type        = number
  default     = 240
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

resource "google_storage_bucket" "finops_json_lake" {
  name                        = "${var.project_id}-plsql-finops-lake"
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = true
}

resource "google_compute_firewall" "finops_ssh_locked" {
  name    = "plsql-finops-allow-ssh-researcher"
  network = "default"

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = [var.allowed_ssh_cidr]
  target_tags   = ["plsql-finops-bench"]
}

resource "google_compute_instance" "finops_db_bench" {
  name         = "plsql-finops-n2-std-8"
  machine_type = "n2-standard-8"
  zone         = var.zone
  tags         = ["plsql-finops-bench"]

  boot_disk {
    auto_delete = true
    initialize_params {
      image = "projects/oracle-linux-cloud/global/images/family/oracle-linux-8"
      size  = 500
      type  = "pd-ssd"
    }
  }

  network_interface {
    network = "default"
    access_config {}
  }

  service_account {
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<-EOF
    #!/bin/bash
    shutdown -h +${var.auto_stop_mins} "PLSQL-FINOPS failsafe auto-shutdown" &
    mkdir -p /opt/oracle/gcs_lake
    chmod 777 /opt/oracle/gcs_lake
  EOF
}

output "instance_external_ip" {
  description = "Ephemeral public IPv4 of the n2-standard-8 benchmark host"
  value       = google_compute_instance.finops_db_bench.network_interface[0].access_config[0].nat_ip
}

output "gcs_bucket_name" {
  description = "Provisioned Google Cloud Storage bucket for M3 External Table JSONL"
  value       = google_storage_bucket.finops_json_lake.name
}