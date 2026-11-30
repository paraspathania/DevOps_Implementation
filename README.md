# Automated Monitoring Stack Using Terraform, AWS, Ansible, and Nagios

An automated Infrastructure-as-Code (IaC) and Configuration Management project that provisions AWS cloud infrastructure with **Terraform** and configures an end-to-end **Nagios Core 4 + NRPE** monitoring stack using **Ansible**.

## Architecture

```text
+-------------------------------------------------------------------+
|                     Local / Control Machine                       |
|  1. Terraform  ---> Provisions AWS VPC, SGs, Key Pair, EC2s       |
|                     & auto-generates ansible/inventory/hosts.ini  |
|  2. Ansible    ---> Runs site.yml over SSH                        |
+-------------------------------------------------------------------+
         |                                           |
         v (SSH)                                     v (SSH)
+------------------------+                 +------------------------+
|   Nagios Core Server   |   NRPE (5666)   |  Monitored Web Hosts   |
|     (AWS EC2 - U22)    | <=============> |  (web1, web2... - U22) |
| - Nagios Core 4        |   ICMP (Ping)   | - Nginx Reverse Proxy  |
| - Apache2 Web UI       |                 | - Smartdoors React UI  |
| - Dynamic Jinja2 CFGs  |                 | - Express API (PM2)    |
|                        |                 | - MongoDB 7.0          |
|                        |                 | - NRPE + App Health    |
+------------------------+                 +------------------------+
```

## Project Structure

```text
.
├── terraform/
│   ├── versions.tf                     # Terraform & AWS/TLS/Local providers
│   ├── variables.tf                    # Configurable region, instance type, counts
│   ├── main.tf                         # VPC, Subnets, SGs, EC2s, SSH key, Inventory
│   ├── outputs.tf                      # Nagios Web UI URL & instance IPs
│   ├── terraform.tfvars.example        # Example variable overrides
│   └── templates/
│       └── inventory.ini.tftpl         # Template for ansible/inventory/hosts.ini
└── ansible/
    ├── ansible.cfg                     # Ansible defaults
    ├── site.yml                        # Main playbook
    ├── group_vars/
    │   └── all.yml                     # Credentials, NRPE & plugin thresholds
    ├── inventory/
    │   └── hosts.ini.example           # Example static inventory
    └── roles/
        ├── nrpe_client/                # Nginx, NRPE agent, check_app_health
        │   ├── files/check_app_health  # Custom Bash Nagios plugin
        │   ├── handlers/main.yml
        │   ├── tasks/main.yml
        │   └── templates/
        │       ├── index.html.j2
        │       └── nrpe_local.cfg.j2
        └── nagios_server/              # Nagios 4, Apache2, dynamic host/service cfg
            ├── handlers/main.yml
            ├── tasks/main.yml
            └── templates/
                ├── monitored_hosts.cfg.j2
                └── nagios4-apache.conf.j2
```

## Prerequisites

1. **AWS Account & AWS CLI** configured (`aws configure` with Access Key, Secret Key, and default region).
2. **Terraform** (`>= 1.5.0`) installed.
3. **Ansible** (`>= 2.14`) installed (on Windows, run Ansible from **WSL2 Ubuntu**).

## Quick Start

### Step 1: Provision AWS Infrastructure with Terraform

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # Optional: customize region/IP/count
terraform init
terraform plan
terraform apply -auto-approve
```

Terraform will create:
- A dedicated VPC, public subnet, Internet Gateway, and route table
- Security Groups (`nagios-sg` and `monitored-sg`, restricting NRPE port `5666` and ICMP to `nagios-sg` only)
- An RSA SSH key pair saved to `ansible/keys/nagios-ansible-stack.pem`
- 1 Nagios Server EC2 instance + 2 Monitored Web Server EC2 instances (`Ubuntu 22.04 LTS`)
- `ansible/inventory/hosts.ini` populated with the live public and private IPs

### Step 2: Configure the Stack with Ansible

From **WSL2 (Ubuntu)** or Linux/macOS:

```bash
cd ansible
chmod 400 keys/nagios-ansible-stack.pem
ansible-playbook site.yml
```

> **Tip:** Override the default Nagios UI password at runtime:
> ```bash
> ansible-playbook site.yml -e "nagios_admin_password=YourStrongPassword"
> ```

### Step 3: Verify & Access Nagios Web UI

1. Get the Nagios URL from Terraform outputs:
   ```bash
   cd terraform && terraform output nagios_web_ui_url
   ```
2. Open `http://<nagios_public_ip>/nagios4` in your browser.
3. Log in with:
   - **Username:** `nagiosadmin`
   - **Password:** `ChangeMe123!` (or the password you set)
4. Navigate to **Hosts** and **Services** to see `web1` and `web2` reporting:
   - `PING`
   - `HTTP`
   - `CPU Load`
   - `Disk Usage`
   - `Logged-in Users`
   - `App Health` (custom `check_app_health` Bash plugin)

## Scaling: Adding a New Monitored Server

Update `monitored_count = 3` in `terraform/terraform.tfvars`, then re-run:

```bash
cd terraform && terraform apply -auto-approve
cd ../ansible && ansible-playbook site.yml
```

Terraform provisions `web3` and updates `ansible/inventory/hosts.ini`; Ansible configures NRPE + Nginx on `web3` and regenerates Nagios host/service definitions automatically.

## Cleanup

Destroy all AWS resources to avoid ongoing charges:

```bash
cd terraform
terraform destroy -auto-approve
```
