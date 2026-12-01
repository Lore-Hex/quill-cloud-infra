// Human administrators of the Azure subscription.
//
// WHY
//
// The tenant's only verified domain is its onmicrosoft.com default, so people
// whose work email is on another domain join as B2B guests: Azure invites the
// email, they redeem it with that address (one-time passcode, or their own
// identity provider), and the guest account is theirs. They administer the
// subscription's resources through Owner on the subscription.
//
// WHAT
//
//   - One B2B invitation per entry in var.administrators. Azure sends its
//     standard invitation email to that address.
//   - Owner on the subscription for each invited user.
//
// Owner covers every resource and role assignment in the subscription. It is
// not a directory role: no one here becomes a Global Administrator of the
// tenant, which would be a separate, deliberate grant.
//
// Removing a person deletes their Owner assignment and their guest user.
//
// The list of people stays out of this public repository: it lives in
// terraform.tfvars (git-ignored; see administrators.example.tfvars) and in
// state. The variable has no default, so a missing tfvars file stops the plan,
// and the validation refuses an empty list or the example's placeholder,
// either of which would plan the removal of every administrator.
//
// WHO APPLIES IT
//
// An existing administrator signed in with `az login` who can invite guests
// and assign Owner, never CI. State sits beside envs/azure-prod's, in Azure.
//
//   cd envs/azure-access
//   cp administrators.example.tfvars terraform.tfvars   # then edit
//   terraform init
//   terraform plan -out=access.tfplan   # per person: invitation, Owner
//   terraform apply access.tfplan
terraform {
  required_version = ">= 1.7"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }

  backend "azurerm" {
    resource_group_name  = "tr-tfstate"
    storage_account_name = "trquilltfstate"
    container_name       = "tfstate"
    key                  = "envs/azure-access/terraform.tfstate"
    use_azuread_auth     = true
  }
}

locals {
  tenant_id       = "2abe2fae-5c28-491d-af5a-6255b33e534e"
  subscription_id = "2fc83893-ca6c-48e4-b090-8860fba33d33"
}

provider "azuread" {
  tenant_id = local.tenant_id
}

provider "azurerm" {
  tenant_id       = local.tenant_id
  subscription_id = local.subscription_id
  features {}
}

variable "administrators" {
  description = "Work emails of the people who administer the subscription. Each is invited as a guest and made Owner."
  type        = set(string)

  validation {
    condition     = length(var.administrators) > 0 && alltrue([for email in var.administrators : !endswith(email, "@example.com")])
    error_message = "No administrators: list real work emails in terraform.tfvars (see administrators.example.tfvars). An empty list or the placeholder would remove every Owner this root manages."
  }

  validation {
    # Lowercase: the provider reads the address back from the user's mail
    # attribute, and a case change plans a replacement (delete and re-invite).
    condition     = alltrue([for email in var.administrators : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email)) && email == lower(email)])
    error_message = "Each administrator must be a lowercase email address."
  }
}

resource "azuread_invitation" "administrator" {
  for_each = var.administrators

  user_email_address = each.value
  user_display_name  = each.value
  user_type          = "Guest"
  // Where the invitation link lands after redemption: this tenant's portal.
  redirect_url = "https://portal.azure.com/${local.tenant_id}"

  // The message block is what makes Azure send its invitation email.
  message {
    language = "en-US"
  }
}

resource "azurerm_role_assignment" "administrator_owner" {
  for_each = azuread_invitation.administrator

  scope                = "/subscriptions/${local.subscription_id}"
  role_definition_name = "Owner"
  principal_id         = each.value.user_id
  principal_type       = "User"
}

output "portal_url" {
  value = "https://portal.azure.com/${local.tenant_id}"
}
