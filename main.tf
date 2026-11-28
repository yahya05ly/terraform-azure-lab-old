# main.tf
# Defines the Azure resources to create

# Region for every resource. Azure for Students only allows some regions:
# if apply fails with "RequestDisallowedByAzure", change this to an allowed one.
variable "location" {
  description = "Azure region"
  type        = string
  default     = "Denmark East"
}

# Strong random password for the VM (instead of a hard-coded one)
resource "random_password" "vm" {
  length           = 20
  special          = true
  override_special = "!@#%*-_"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

# Resource Group – container for all resources
resource "azurerm_resource_group" "rg" {
  name     = "tf-manual-rg"
  location = var.location

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Virtual Network – isolated network in Azure
resource "azurerm_virtual_network" "vnet" {
  name                = "tf-manual-vnet"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  address_space       = ["10.0.0.0/16"]

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Subnet – IP range within the Virtual Network
resource "azurerm_subnet" "subnet" {
  name                 = "tf-manual-subnet"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

# Public IP – to access VM from internet
resource "azurerm_public_ip" "ip" {
  name                = "tf-manual-ip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard" # Basic public IPs are retired in Azure

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Network Security Group – firewall rules (allow SSH and HTTP)
resource "azurerm_network_security_group" "nsg" {
  name                = "tf-manual-nsg"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "HTTP"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Network Interface – connects VM to network
resource "azurerm_network_interface" "nic" {
  name                = "tf-manual-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.ip.id
  }

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Associate Network Security Group with Network Interface
resource "azurerm_network_interface_security_group_association" "nsg_assoc" {
  network_interface_id      = azurerm_network_interface.nic.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

# Linux Virtual Machine – Ubuntu server
resource "azurerm_linux_virtual_machine" "vm" {
  name                            = "tf-manual-vm"
  location                        = azurerm_resource_group.rg.location
  resource_group_name             = azurerm_resource_group.rg.name
  size                            = "Standard_B1ms"
  network_interface_ids           = [azurerm_network_interface.nic.id]
  admin_username                  = "azureuser"
  admin_password                  = random_password.vm.result
  disable_password_authentication = false

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  # Ubuntu 22.04 LTS (the 18.04 image in the lab handout is retired)
  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # Install nginx when VM starts
  custom_data = base64encode(<<-EOF
    #!/bin/bash
    apt-get update
    apt-get install -y nginx
    systemctl start nginx
    systemctl enable nginx
    echo "<h1>Hello from Terraform!</h1>" > /var/www/html/index.html
  EOF
  )

  tags = {
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}
