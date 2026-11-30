output "nagios_web_ui_url" {
  description = "URL to access the Nagios Core web interface"
  value       = "http://${aws_instance.nagios_server.public_ip}/nagios4"
}

output "nagios_server_public_ip" {
  description = "Public IP of the Nagios Core server"
  value       = aws_instance.nagios_server.public_ip
}

output "nagios_server_private_ip" {
  description = "Private IP of the Nagios Core server"
  value       = aws_instance.nagios_server.private_ip
}

output "monitored_hosts_public_ips" {
  description = "Public IPs and URLs of monitored web servers"
  value = {
    for idx, instance in aws_instance.monitored_hosts :
    "web${idx + 1}" => {
      public_ip  = instance.public_ip
      private_ip = instance.private_ip
      web_url    = "http://${instance.public_ip}"
    }
  }
}

output "ssh_private_key_path" {
  description = "Path to the generated SSH private key for Ansible"
  value       = local_file.private_key.filename
}

output "ansible_inventory_path" {
  description = "Path to the generated Ansible inventory"
  value       = local_file.ansible_inventory.filename
}
