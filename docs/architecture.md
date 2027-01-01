# Architecture

A fifteen-person Almaty startup gets one Linux server and a standard Windows workstation. Our lab has one of each, running side by side on one laptop in VMware Workstation Pro, and everything after the OS install is scripted.

## Diagram

```mermaid
flowchart LR
    subgraph host["Main lab laptop (Ayaulym) - VMware Workstation Pro"]
        direction LR
        subgraph lab["VMnet1 - host-only 192.168.60.0/24 (DHCP off)"]
            ws01["ws01 - Windows 11 Enterprise Evaluation<br/>192.168.60.21<br/>Employees / ITAdmins<br/>Task: DiskSpaceCheck"]
            srv01["srv01 - Ubuntu Server 24.04<br/>192.168.60.10<br/>Samba: company, personal, it<br/>SSH, cron: backup"]
            hostif["Host adapter VMnet1<br/>192.168.60.1"]
        end
        nat["VMnet8 - VMware NAT"]
    end
    internet(("Internet<br/>apt only"))

    ws01 -- "SMB 445, SSH 22, ping" --> srv01
    srv01 -- "ping" --> ws01
    hostif -. "SSH for admins" .-> srv01
    srv01 -- "adapter 1 (NAT)" --> nat --> internet
```

Text version, in case the diagram does not render:

```
                 Main lab laptop (VMware Workstation Pro)
 +----------------------------------------------------------------+
 |  VMnet1 host-only 192.168.60.0/24 (no DHCP, no gateway)          |
 |                                                                  |
 |   [ws01] .21 ---- SMB 445 / SSH 22 / ping ---->  [srv01] .10 ---- VMnet8 NAT ---> internet (apt)
 |   Windows 11 Enterprise Eval                     Ubuntu Server 24.04
 |                                                                  |
 |   [host adapter VMnet1] .1  (SSH to srv01 for admins)            |
 +----------------------------------------------------------------+
```

## Addressing table

| Host | Role | Interface | IP | Mask | Gateway | DNS |
|---|---|---|---|---|---|---|
| srv01 | Linux server | `ens34` (2nd adapter, VMnet1 host-only) | 192.168.60.10 | 255.255.255.0 (/24) | none on this interface | none: `/etc/hosts` |
| srv01 | Linux server | `ens33` (1st adapter, NAT / VMnet8) | DHCP from VMware NAT | 255.255.255.0 | VMware NAT gateway | via systemd-resolved |
| ws01 | Windows workstation | `Ethernet0` (VMnet1 host-only) | 192.168.60.21 | 255.255.255.0 (/24) | none | none: `hosts` file |
| host | Main lab laptop | *VMware Network Adapter VMnet1* | 192.168.60.1 | 255.255.255.0 | n/a | n/a |

Interface names are what VMware Workstation usually gives; they can differ (check with `ip -br addr` and `Get-NetAdapter`). That is why the setup scripts take the interface name as an argument (decisions.md, decision 3).

Address plan inside 192.168.60.0/24, so it can grow to 15 people:

| Range | Use |
|---|---|
| .1 | host / future router |
| .10 – .19 | servers (srv01 = .10) |
| .20 – .49 | workstations (ws01 = .21) |
| .50 – .254 | free (future DHCP pool) |

Names: `srv01.lab.internal` and `ws01.lab.internal`, short names `srv01` and `ws01`. `.internal` is the suffix reserved for private use; `.local` is avoided because Windows and Linux treat it as mDNS.

## Virtual machines

| | srv01 | ws01 |
|---|---|---|
| OS | Ubuntu Server 24.04 LTS, no desktop | Windows 11 Enterprise Evaluation |
| vCPU | 2 | 2 |
| RAM | 2 GB (1 GB works) | 4 GB (Windows 11 minimum) |
| Disk | 25 GB | 64 GB (Windows 11 minimum) |
| Firmware | default | UEFI + Secure Boot + virtual TPM 2.0 (VM encrypted, "only files needed for TPM") |
| Network adapter 1 | NAT (VMnet8) | Host-only (VMnet1) |
| Network adapter 2 | Custom: VMnet1 (host-only) | — |

Total guest RAM is 6 GB, so the lab runs on a 16 GB laptop with room for the host OS and a browser.

Three copies of the lab: the **main lab** (both VMs) is on Ayaulym's laptop; an identical **backup lab** (both VMs) is on Zhansaya's laptop, where she also checks Ayaulym's PowerShell scripts and the network; Togzhan writes and tests the bash scripts on an Ubuntu 24.04 **ARM** VM in VMware Fusion on a Mac with Apple M2.

## Services and ports

| Service | Runs on | Port | Allowed from | Used by |
|---|---|---|---|---|
| Samba (smbd) | srv01 | TCP 445 | 192.168.60.0/24 (ufw) | ws01 users: `\\srv01\company`, `\\srv01\personal`, `\\srv01\it` |
| OpenSSH server | srv01 | TCP 22 | 192.168.60.0/24 (ufw) | `ssh admin@srv01` from ws01 and from the host |
| ICMP echo | both | — | lab network (ufw default / Windows rule `LAB-ICMPv4-In`) | ping by name |

Samba is bound to `lo` and the lab interface only, so it never listens on the NAT side.

## Accounts and groups

| Concept | Linux (srv01) | Windows (ws01) |
|---|---|---|
| Every employee | group `employees` | local group `Employees` + built-in Users |
| IT administrators | group `itadmins` (+ `employees`), sudo via `/etc/sudoers.d/itadmins` | local group `ITAdmins` (+ `Employees`) + built-in Administrators |
| Install-time admin | `sysadmin` (created by the Ubuntu installer); `admin` (created after the install with `adduser`, member of `sudo`) | `localadmin` (created during Windows setup) |
| Roles accepted by onboarding | developer, sales, management → employees; admin → employees + itadmins | same |

What a staff user cannot do and an admin can (the demo for the requirement):

| Test | Staff user (e.g. `aliya`, developer) | Admin user (e.g. `timur`, admin) |
|---|---|---|
| Linux: `sudo -l` | "Sorry, user aliya may not run sudo on srv01." | lists `(ALL : ALL) ALL` |
| Linux: `ls /srv/share/it` | Permission denied | listing |
| Windows: open `\\srv01\it` | Access denied | opens |
| Windows: open `C:\CompanyData\IT` | Access denied | opens |
| Windows: Run as administrator | UAC asks for an admin's password | UAC asks only Yes/No |

## Data layout

```
srv01:/srv/share/            root:root        0755
        public/              root:employees   2770  -> \\srv01\company
        users/               root:root        0711  (traverse only, no listing)
          <username>/        user:user        0700  -> \\srv01\personal
        it/                  root:itadmins    2770  -> \\srv01\it
srv01:/var/backups/share/    root             0700  share-YYYYmmdd-HHMMSS.tar.gz, newest 7

ws01:C:\CompanyData\         inheritance off; SYSTEM, Administrators, ITAdmins full; Employees open-only
        Users\<username>\    the user: Modify; others: none
        IT\                  admins only
        Logs\disk-check.log  written by the scheduled task
ws01:C:\CompanyTools\        SYSTEM, Administrators full; Users read  (scripts run by SYSTEM)
```

## Automation

| Task | Linux (bash) | Windows (PowerShell) |
|---|---|---|
| Node setup | `setup-linux-node.sh <iface>` | `Setup-WindowsNode.ps1 -InterfaceAlias <name>` |
| Onboarding | `onboard-user.sh <user> <role>` | `Onboard-User.ps1 -Username <user> -Role <role>` |
| Inventory | `inventory.sh <file.csv>` | `Get-Inventory.ps1 -OutputPath <file.csv>` |
| Maintenance (required) | `backup-share.sh <src> <dest> <keep>`, cron hourly at :17 | — |
| Maintenance (extra) | — | `Test-DiskSpace.ps1`, Task Scheduler at startup + hourly |

Why each task went to its shell is in [decisions.md](decisions.md), decision 9.

### Inventory format

Both inventory scripts write exactly this, so files from both nodes can be concatenated:

```
timestamp,hostname,os,os_version,cpu_model,cpu_logical,ram_total_mib,disk_total_gib,disk_free_gib,ip,mac,uptime_seconds
"2027-01-05T18:11:09+05:00","srv01","Ubuntu","24.04","Intel(R) Core(TM) i5 ...","2","1923","11.2","6.6","192.168.60.10","00:0c:29:aa:bb:cc","3605"
"2027-01-05T18:12:40+05:00","ws01","Microsoft Windows 11 Enterprise Evaluation","10.0.26100","Intel(R) Core(TM) i5 ...","2","4096","63.4","41.2","192.168.60.21","00:0c:29:dd:ee:ff","5120"
```

Rules: header unquoted, every value quoted, `.` as decimal separator, ISO 8601 time with offset, hostname and MAC lowercase, sizes in MiB/GiB (1024-based), LF line endings, UTF-8 without BOM. The RAM figure is what the OS reports, so Linux shows slightly less than the VM setting (the kernel reserves some). The example rows above show the format; the real ones are in `evidence/`.
