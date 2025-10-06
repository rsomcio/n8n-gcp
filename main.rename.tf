# https://github.com/devops-by-example/tutorials/blob/master/lessons/018/main.tf
locals {
  project_id = "variable/placeholder"
  image      = "ubuntu-2404-noble-amd64-v20251001"
}

variable "volume_id" {
  description = "The ID of the persistent disk to attach"
  type        = string
  default     = "datadisk"
}

provider "google" {
  project = local.project_id
  region  = "us-west2"
}

resource "google_service_account" "default" {
  account_id = "default-sa"
}

resource "google_compute_network" "main" {
  name                    = "main"
  auto_create_subnetworks = false
}

resource "google_compute_disk" "datadisk" {
  name = "datadisk"
  type = "pd-standard"
  size = 105 # Size in GB
  zone = "us-west2-a"
}


resource "google_compute_subnetwork" "public" {
  name          = "public"
  ip_cidr_range = "10.0.0.0/24"
  region        = "us-west2"
  network       = google_compute_network.main.id
}

resource "google_compute_subnetwork" "private" {
  name          = "private"
  ip_cidr_range = "10.0.1.0/24"
  region        = "us-west2"
  network       = google_compute_network.main.id
}

resource "google_compute_router" "router" {
  name    = "router"
  network = google_compute_network.main.id
  bgp {
    asn            = 64514
    advertise_mode = "CUSTOM"
  }
}

resource "google_compute_router_nat" "nat" {
  name                               = "nat"
  router                             = google_compute_router.router.name
  region                             = google_compute_router.router.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = "private"
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
}

resource "google_compute_firewall" "ssh" {
  name    = "remote-access"
  network = google_compute_network.main.id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
}

resource "google_compute_firewall" "traefik" {
  name    = "traefik-access"
  network = google_compute_network.main.id

  allow {
    protocol = "tcp"
    ports    = ["80", "443", "5678"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["http-https-web-server"]
}

resource "google_compute_project_metadata" "ssh_key" {
  metadata = {
    ssh-keys = <<EOF
    # ssh-keygen -t ed25519 -f ~/.ssh/NAME -C "NAME"
    # format: username:ssh-ed25519 XXXXXXXXXXX username@domain.com
    EOF
  }
}

resource "google_compute_instance" "instance_name" {
  name         = "instance_name"
  machine_type = "e2-micro"
  zone         = "us-west2-a"

  boot_disk {
    initialize_params {
      image = local.image
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.public.id
    access_config {}
  }

  service_account {
    email  = google_service_account.default.email
    scopes = ["cloud-platform"]
  }
  tags = ["http-https-web-server"]

}

resource "google_compute_attached_disk" "default" {
  disk     = var.volume_id
  instance = google_compute_instance.n8n001.id
}

output "n8n001_ip" {
  value = google_compute_instance.n8n001.network_interface.0.access_config.0.nat_ip
}
