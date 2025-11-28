# provider "aws" {
#   region = var.aws_region_01
# }
# this will provide a list of all available AWS regions
data "aws_regions" "available" {
  # Optional: filter to only enabled regions
  all_regions = false
}

data "aws_availability_zones" "available" {
  # https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/availability_zones
  state = "available"
}

# aws ec2 describe-images --region us-east-2 --filters "Name=name, Values=al2023-ami-2023*"
data "aws_ami" "amazon_linux_2023_x64" {
  # https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ami 
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023*"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "amazon_linux_2023_arm" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023*"]
  }
  filter {
    name   = "architecture"
    values = ["arm64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  required_tags = {
    owner   = var.owner,
    project = var.project_name,
  }
  tags           = merge(var.resource_tags, local.required_tags)
  admin_username = "ec2-user"
  # create 6 subnets: 3 for public subnets, 3 for private subnets
  # by adding 3 bytes, we create subnets with a /27 mask (32 - 3 = 27)
  # each subnet will have 32 IP addresses (2^5 = 32) 
  subnet_list = cidrsubnets(var.vpc_cidr, 3, 3, 3, 3, 3, 3)
  # subnet_list is a list of strings
  /*  Returns:
  [
    "192.168.7.0/27",     # string
    "192.168.7.32/27",    # string
    "192.168.7.64/27",    # string
    "192.168.7.96/27",    # string
    "192.168.7.128/27",   # string
    "192.168.7.160/27"    # string
  ]*/
  # chunklist function divides a list into sublists of a specified size. it creates a list of lists.
  private_subnet_list     = chunklist(local.subnet_list, 3)[0]
  public_subnet_list      = chunklist(local.subnet_list, 3)[1]
  availability_zone_count = 3
  availability_zone_list  = slice(data.aws_availability_zones.available.names, 0, local.availability_zone_count)

}

locals {
  # depends_on = [aws_network_interface.crdb] 
  # this is defined in the network.tf file
  ip_list     = join(" ", aws_network_interface.crdb[*].private_ip)
  join_string = (var.join_string != "" ? var.join_string : join(",", aws_network_interface.crdb[*].private_ip))
}

locals {
  # depends_on = [aws_instance.crdb]
  ip_list_public     = join(" ", aws_instance.crdb[*].public_ip)
  join_string_public = (var.join_string != "" ? var.join_string : join(",", aws_instance.crdb[*].public_ip))
}

locals {
  ami_id = (var.crdb_arm_release == "no" ? "${data.aws_ami.amazon_linux_2023_x64.id}" : "${data.aws_ami.amazon_linux_2023_arm.id}")
}

# ----------------------------------------
# The following was created to account for NetSkope Tunneling  
# ----------------------------------------
variable "whitelist_ips" {
  description = "A list of IP CIDR ranges to allow as clients.  The IPs listed below are Netskope IP Ranges"
  default     = ["8.36.116.0/24", "8.39.144.0/24", "31.186.239.0/24", "163.116.128.0/17", "162.10.0.0/17"]
  type        = list(string)
}

#TRS
locals {
  haproxy_public_ip = var.include_ha_proxy == "yes" && var.create_ec2_instances == "yes" ? aws_instance.haproxy[0].public_ip : ""

}
