# `tofu test` with a simulated provider: no account and no network.
mock_provider "digitalocean" {
  mock_resource "digitalocean_droplet" {
    defaults = {
      id = "1"
    }
  }
}

variables {
  name             = "shop-production"
  region           = "sgp1"
  size             = "s-1vcpu-2gb"
  ssh_public_key   = "ssh-ed25519 AAAAexample ada@laptop"
  ssh_from         = ["198.51.100.7/32"]
  domain           = "shop.example.com"
  state_passphrase = "only for this test"
}

run "only_the_web_is_open_to_everyone" {
  command = plan
  assert {
    condition     = toset([for r in digitalocean_firewall.server.inbound_rule : "${r.protocol}/${r.port_range}" if contains(r.source_addresses, "0.0.0.0/0")]) == toset(["tcp/80", "tcp/443", "udp/443"])
    error_message = "A port other than the web's is open to everyone."
  }
  assert {
    condition     = [for r in digitalocean_firewall.server.inbound_rule : r.source_addresses if r.port_range == "22"] == [toset(["198.51.100.7/32"])]
    error_message = "SSH must be open only to ssh_from."
  }
  assert {
    condition     = length(digitalocean_record.site) == 0 && length(digitalocean_ssh_key.deploy) == 1
    error_message = "Without a zone there is no DNS record, and a new key is added."
  }
}

run "a_record_in_a_hosted_zone" {
  command = plan
  variables {
    dns_zone = "example.com"
  }
  assert {
    condition     = digitalocean_record.site[0].name == "shop"
    error_message = "The record must be relative to the zone."
  }
}

run "a_record_for_the_zone_itself" {
  command = plan
  variables {
    domain   = "example.com"
    dns_zone = "example.com"
  }
  assert {
    condition     = digitalocean_record.site[0].name == "@"
    error_message = "The zone itself is @."
  }
}

run "a_key_the_account_has_is_used" {
  command = plan
  override_data {
    target = data.digitalocean_ssh_keys.all
    values = {
      ssh_keys = [{ id = 42, name = "laptop", fingerprint = "x", public_key = "ssh-ed25519 AAAAexample" }]
    }
  }
  assert {
    condition     = length(digitalocean_ssh_key.deploy) == 0 && contains(digitalocean_droplet.server.ssh_keys, "42")
    error_message = "The account's own key must be used."
  }
}

run "ssh_needs_a_source" {
  command = plan
  variables {
    ssh_from = []
  }
  expect_failures = [var.ssh_from]
}

run "another_zone_is_refused" {
  command = plan
  variables {
    dns_zone = "other.com"
  }
  expect_failures = [var.dns_zone]
}
