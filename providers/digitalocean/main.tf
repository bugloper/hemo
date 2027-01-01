# One server on DigitalOcean, for `hemo infra`. `hemo setup` does everything inside the server.
#
# A provider is a folder like this one. hemo sets the variables in variables.tf and reads the
# output `address`, so a new provider needs the same ones, and the same `terraform` block.

terraform {
  required_version = "~> 1.13.14"
  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.115"
    }
  }
  backend "local" {}
  encryption {
    key_provider "pbkdf2" "hemo" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "hemo" {
      keys = key_provider.pbkdf2.hemo
    }
    state {
      method   = method.aes_gcm.hemo
      enforced = true
    }
    plan {
      method   = method.aes_gcm.hemo
      enforced = true
    }
  }
}

# The token comes from DIGITALOCEAN_TOKEN, which only the provider reads.
provider "digitalocean" {}

# An account can't hold the same key twice, so use the one that is there unless it's ours.
data "digitalocean_ssh_keys" "all" {}

locals {
  key_body = join(" ", slice(split(" ", trimspace(var.ssh_public_key)), 0, 2))
  existing = [for k in data.digitalocean_ssh_keys.all.ssh_keys : tostring(k.id) if k.name != var.name && startswith(k.public_key, local.key_body)]
}

resource "digitalocean_ssh_key" "deploy" {
  count      = length(local.existing) == 0 ? 1 : 0
  name       = var.name
  public_key = var.ssh_public_key
}

resource "digitalocean_droplet" "server" {
  name     = var.name
  region   = var.region
  size     = var.size
  image    = "ubuntu-24-04-x64"
  ssh_keys = length(local.existing) == 0 ? [digitalocean_ssh_key.deploy[0].id] : [local.existing[0]]

  lifecycle {
    # Replacing the server would delete its database, so only `hemo infra destroy` may.
    prevent_destroy = !var.allow_destroy
    # Both matter only for the first login, and a change would replace the server.
    ignore_changes = [image, ssh_keys]
  }
}

resource "digitalocean_firewall" "server" {
  name        = var.name
  droplet_ids = [digitalocean_droplet.server.id]

  inbound_rule {
    protocol         = "tcp"
    port_range       = "22"
    source_addresses = var.ssh_from
  }
  dynamic "inbound_rule" {
    for_each = [["tcp", "80"], ["tcp", "443"], ["udp", "443"]]
    content {
      protocol         = inbound_rule.value[0]
      port_range       = inbound_rule.value[1]
      source_addresses = ["0.0.0.0/0", "::/0"]
    }
  }

  dynamic "outbound_rule" {
    for_each = ["tcp", "udp"]
    content {
      protocol              = outbound_rule.value
      port_range            = "1-65535"
      destination_addresses = ["0.0.0.0/0", "::/0"]
    }
  }
  outbound_rule {
    protocol              = "icmp"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
}

resource "digitalocean_record" "site" {
  count  = var.dns_zone == "" ? 0 : 1
  domain = var.dns_zone
  type   = "A"
  name   = var.domain == var.dns_zone ? "@" : trimsuffix(var.domain, ".${var.dns_zone}")
  value  = digitalocean_droplet.server.ipv4_address
  ttl    = 300
}

output "address" {
  value = digitalocean_droplet.server.ipv4_address
}
