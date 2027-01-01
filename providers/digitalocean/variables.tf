variable "name" {
  description = "Names everything that is created: the app and the environment."
  type        = string
}

variable "region" {
  description = "The provider's own name for a place, such as sgp1."
  type        = string
}

variable "size" {
  description = "The provider's own name for a server size, such as s-1vcpu-2gb."
  type        = string
}

variable "ssh_public_key" {
  description = "The key that can log in as root until `hemo setup` turns that off."
  type        = string
}

variable "ssh_from" {
  description = "The networks that may connect to port 22."
  type        = list(string)
  validation {
    condition     = length(var.ssh_from) > 0 && alltrue([for a in var.ssh_from : can(cidrhost(a, 0))])
    error_message = "cloud.ssh_from must list networks such as 198.51.100.7/32, separated by commas."
  }
}

variable "domain" {
  description = "The app's domain."
  type        = string
}

variable "dns_zone" {
  description = "A domain whose DNS this provider already hosts. Empty creates no record."
  type        = string
  default     = ""
  validation {
    condition     = var.dns_zone == "" || var.domain == var.dns_zone || endswith(var.domain, ".${var.dns_zone}")
    error_message = "web.domain must be cloud.dns_zone or end with it."
  }
}

variable "allow_destroy" {
  description = "Set only by `hemo infra destroy`."
  type        = bool
  default     = false
}

variable "state_passphrase" {
  description = "Encrypts the state and plan files."
  type        = string
  sensitive   = true
}
