# Project Report: Automated Cloud Infrastructure, Application Hosting, and Continuous Monitoring Stack Using Terraform, AWS, Ansible, and Nagios

**Course:** INT333 — DevOps Advance Configuration Management  
**Submitted by:** [Your Name]  
**Registration No.:** [Your Reg. No.]  
**Section:** [Section]  
**Submitted to:** [Faculty Name]  

---

## Abstract

Modern cloud-native infrastructure requires both automated provisioning and continuous health monitoring to eliminate manual configuration drift and reduce mean time to detection (MTTD). This project implements an end-to-end automated DevOps pipeline on **Amazon Web Services (AWS)** using **Terraform** for Infrastructure as Code (IaC), **Ansible** for agentless configuration management, **Nagios Core 4** with **NRPE** for continuous infrastructure and application monitoring, and **Nginx + PM2 + MongoDB** to host a real-world MERN stack web application (**Indfes Smartdoors**).

With two commands (`terraform apply` and `ansible-playbook site.yml`), the system provisions a dedicated AWS VPC, security groups, SSH key pair, and Ubuntu 22.04 LTS EC2 instances; dynamically generates the Ansible inventory; deploys the full MERN application; and configures Nagios to monitor host availability, HTTP status, CPU load, disk usage, logged-in users, and application-level response time via a custom Bash plugin (`check_app_health`).

---

## 1. Introduction

Traditional server provisioning and monitoring setup is manual, repetitive, and error-prone. An administrator must provision virtual machines, configure firewall rules, install web servers and runtime dependencies, deploy application code, install monitoring agents, and manually update monitoring configuration files whenever a new server is added.

This project unifies **Infrastructure as Code (Terraform)**, **Configuration Management (Ansible)**, **Application Hosting (MERN + Nginx + PM2)**, and **Continuous Monitoring (Nagios Core 4 + NRPE)** into a single repeatable, version-controlled workflow on **AWS**.

---

## 2. Problem Statement

Setting up cloud infrastructure and Nagios monitoring manually introduces several operational challenges:
1. **Configuration Drift:** Hand-configured servers diverge over time, causing inconsistent deployments.
2. **Manual Monitoring Enrollment:** Adding a new web server requires manually editing Nagios host/service files and restarting services.
3. **Lack of Application-Level Visibility:** Standard host checks (ping) do not verify whether a backend API or database-backed web application is actually responding within acceptable latency thresholds.
4. **Cloud Provisioning Overhead:** Spinning up VPCs, subnets, security groups, and EC2 instances through the AWS Console is slow and not reproducible.

There is a need for an automated solution that provisions AWS infrastructure, hosts a production-ready web application, and automatically enrolls every server into Nagios monitoring without manual file editing.

---

## 3. Objectives

1. **Provision AWS Cloud Infrastructure with Terraform:** Automate the creation of a VPC, public subnet, Internet Gateway, route table, least-privilege Security Groups, SSH key pair, and Ubuntu 22.04 LTS EC2 instances.
2. **Automate Inventory Generation:** Use Terraform `templatefile()` to dynamically generate `ansible/inventory/hosts.ini` with live public and private EC2 IP addresses.
3. **Host a Real-World Web Application on AWS:** Deploy the **Indfes Smartdoors** MERN stack (`React/Vite` frontend, `Express.js` REST API managed by `PM2`, `MongoDB 7.0` database, and `Nginx` reverse proxy) using an idempotent Ansible role (`smartdoors_app`).
4. **Automate Nagios Server & NRPE Agent Deployment:** Use Ansible roles (`nagios_server` and `nrpe_client`) to install Nagios Core 4, Apache2 Web UI, NRPE agents, and standard plugins.
5. **Dynamic Nagios Configuration with Jinja2:** Generate Nagios host and service definitions directly from the `[monitored]` Ansible inventory group.
6. **Custom Application Health Plugin:** Develop and deploy a Bash Nagios plugin (`check_app_health`) that measures HTTP status codes and response latency in milliseconds with Nagios performance data.
7. **Demonstrate Idempotency and Scalability:** Support scaling the number of monitored web servers by changing a single variable (`monitored_count`) and re-running Terraform and Ansible.

---

## 4. System Architecture

```text
+-----------------------------------------------------------------------+
|                    Control / Local Workstation                        |
|  1. Terraform  ---> Provisions AWS VPC, SGs, Key Pair, EC2 Instances  |
|                     & auto-generates ansible/inventory/hosts.ini      |
|  2. Ansible    ---> Executes site.yml over SSH (Ubuntu 22.04 LTS)     |
+-----------------------------------------------------------------------+
             |                                           |
             v (SSH: 22)                                 v (SSH: 22)
+----------------------------+             +----------------------------+
|     Nagios Core Server     | NRPE (5666) |    Monitored Web Hosts     |
|     (AWS EC2 - Ubuntu)     |<===========>|  (web1, web2... - Ubuntu)  |
| - Nagios Core 4 + Plugins  | ICMP (Ping) | - Nginx (Port 80 + Proxy)  |
| - Apache2 Web UI (/nagios4)|             | - Smartdoors React SPA     |
| - Dynamic monitored_hosts  |             | - Express API (PM2 :5000)  |
|   configuration (Jinja2)   |             | - MongoDB 7.0 (:27017)     |
|                            |             | - NRPE + check_app_health  |
+----------------------------+             +----------------------------+
```

### Network & Security Design (AWS VPC)
- **VPC (`10.0.0.0/16`)** with a public subnet (`10.0.1.0/24`), Internet Gateway, and public route table.
- **`nagios-sg` Security Group:** Allows inbound SSH (`22`) and HTTP (`80` for Nagios Web UI).
- **`monitored-sg` Security Group:** Allows inbound SSH (`22`), HTTP (`80` for Smartdoors web traffic), and **restricts NRPE (`5666`) and ICMP (Ping) exclusively to `nagios-sg`**.

---

## 5. Tech Stack

| Category | Tool / Technology | Purpose |
| :--- | :--- | :--- |
| **Cloud Provider** | AWS (VPC, EC2, Security Groups) | Cloud hosting and network isolation |
| **Infrastructure as Code** | Terraform (`>= 1.5.0`) | Automated AWS provisioning & inventory generation |
| **Configuration Management** | Ansible | Agentless server & app configuration via roles |
| **Monitoring Engine** | Nagios Core 4 | Host/service checks, state tracking, and Web UI |
| **Remote Agent** | NRPE (`nagios-nrpe-server`) | Secure remote execution of system & app checks |
| **Templating** | Jinja2 (`.j2`) & Terraform (`.tftpl`) | Dynamic inventory, Nginx, and Nagios config generation |
| **Custom Plugin** | Bash (`check_app_health`) | HTTP availability and latency check (ms) |
| **Web & Reverse Proxy** | Nginx, Apache2 | Serves React SPA + proxies `/api/`; serves Nagios UI |
| **Application Stack** | MERN (MongoDB 7.0, Express, React/Vite, Node 20, PM2) | Hosted **Indfes Smartdoors** web application |
| **Operating System** | Ubuntu 22.04 LTS (Jammy) | Base AMI for all EC2 instances |

---

## 6. Implementation Details

### 6.1 Terraform Infrastructure (`terraform/`)
- **`versions.tf` & `variables.tf`:** Pins Terraform/provider versions (`aws`, `tls`, `local`) and defines configurable parameters (`aws_region`, `instance_type`, `monitored_count`, `allowed_ssh_cidr`).
- **`main.tf`:**
  - Queries the latest Canonical Ubuntu 22.04 LTS AMI dynamically via `data "aws_ami" "ubuntu"`.
  - Generates a 4096-bit RSA SSH key pair (`tls_private_key`) and registers it in AWS (`aws_key_pair`), saving the private key locally to `ansible/keys/nagios-ansible-stack.pem`.
  - Creates the VPC, subnet, IGW, route table, security groups, `nagios_server` EC2 instance, and `monitored_hosts` EC2 instances (`count = var.monitored_count`).
  - Uses `local_file` with `templates/inventory.ini.tftpl` to automatically write `ansible/inventory/hosts.ini`.
- **`outputs.tf`:** Prints the Nagios Web UI URL (`http://<nagios_ip>/nagios4`), monitored web URLs, and IP addresses.

### 6.2 Ansible Roles & Playbook (`ansible/`)
- **`site.yml`:** Waits for SSH readiness (`wait_for_connection`), applies `nrpe_client` and `smartdoors_app` to `[monitored]`, and applies `nagios_server` to `[nagios]`.
- **`roles/nrpe_client`:**
  - Installs `nginx`, `nagios-nrpe-server`, `nagios-plugins`, and `curl`.
  - Deploys `files/check_app_health` to `/usr/lib/nagios/plugins/check_app_health`.
  - Templates `/etc/nagios/nrpe_local.cfg` so `allowed_hosts` accepts connections only from localhost and the Nagios server's private IP.
  - Defines NRPE commands: `check_load`, `check_root_disk`, `check_users`, `check_http_local`, and `check_app_health`.
- **`roles/smartdoors_app`:**
  - Installs Node.js 20 LTS, PM2, Git, and MongoDB 7.0.
  - Clones `https://github.com/paraspathania/smartdoors_indfes.git` to `/opt/smartdoors`.
  - Configures `server/.env` (`PORT=5000`, `MONGO_URI`, `JWT_SECRET`), installs dependencies, seeds the database once (`node seed.js`), and runs `server.js` under PM2 with systemd startup persistence.
  - Builds the React/Vite client with `VITE_API_URL=/api` and configures Nginx to serve `client/dist` on port `80`, proxy `/api/` to `127.0.0.1:5000/api/`, and expose `/api-health` for Nagios monitoring.
- **`roles/nagios_server`:**
  - Installs `nagios4`, `nagios-plugins`, `nagios-nrpe-plugin`, and `apache2`.
  - Enables required Apache modules (`rewrite`, `cgi`, `auth_basic`) and configures `nagiosadmin` authentication.
  - Renders `/etc/nagios4/conf.d/monitored_hosts.cfg` from `monitored_hosts.cfg.j2` by iterating over `groups['monitored']`.
  - Validates the Nagios configuration using `nagios4 -v /etc/nagios4/nagios.cfg` before restarting services via handlers.

### 6.3 Custom Nagios Plugin (`check_app_health`)
The Bash plugin uses `curl` to query `http://127.0.0.1/api-health` and measures both HTTP status code and response time in milliseconds:
- **OK (0):** HTTP `2xx/3xx` and response time `< 500 ms`
- **WARNING (1):** HTTP `2xx/3xx` and response time `>= 500 ms`
- **CRITICAL (2):** Connection failure, HTTP `>= 400`, or response time `>= 1500 ms`
- **UNKNOWN (3):** Missing dependency or invalid arguments

---

## 7. Monitored Metrics

For every server in the `[monitored]` group, Nagios automatically tracks:
1. **Host Availability (`PING`):** ICMP reachability via `check_ping`.
2. **HTTP Service (`HTTP`):** Web server availability on port 80 via `check_http`.
3. **CPU Load (`CPU Load`):** 1/5/15-minute load averages via NRPE `check_load`.
4. **Disk Usage (`Disk Usage`):** Root filesystem (`/`) free space via NRPE `check_root_disk`.
5. **Active Sessions (`Logged-in Users`):** Current logged-in users via NRPE `check_users`.
6. **Application Health (`App Health`):** End-to-end Nginx + Express API availability and latency via NRPE `check_app_health`.

---

## 8. Deployment & Verification Workflow

1. **Provision Infrastructure:**
   ```bash
   cd terraform
   terraform init
   terraform apply -auto-approve
   ```
2. **Configure Servers & Deploy Application:**
   ```bash
   cd ../ansible
   chmod 400 keys/nagios-ansible-stack.pem
   ansible-playbook site.yml
   ```
3. **Verify Services:**
   - Access the **Smartdoors Web Application** at `http://<web1_public_ip>`.
   - Access the **Nagios Core Web UI** at `http://<nagios_public_ip>/nagios4` using `nagiosadmin`.
   - Confirm all 6 services per monitored host report `OK` status in the Nagios dashboard.
4. **Scale & Cleanup:**
   - Scale by updating `monitored_count` in `terraform.tfvars` and re-running `terraform apply` + `ansible-playbook site.yml`.
   - Tear down all AWS resources with `terraform destroy -auto-approve` to prevent ongoing cloud costs.

---

## 9. Conclusion

This project demonstrates a complete, production-aligned DevOps workflow combining **Terraform**, **AWS**, **Ansible**, and **Nagios Core 4**. Instead of monitoring dummy pages, the stack provisions real cloud infrastructure, deploys a full-stack MERN application (**Indfes Smartdoors**), enforces network-level security via AWS Security Groups and NRPE `allowed_hosts`, and provides real-time infrastructure and application-level observability through Nagios.
