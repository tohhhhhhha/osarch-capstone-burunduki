# Decision log

Each entry: what we considered, what we chose, why, and what it costs us. Any of the three of us can be asked about any entry at the defence.

---

## Decision 1: VMware as the hypervisor

**Date:** 22.12.2026
**Considered:** VirtualBox 7, VMware Workstation Pro / Fusion Pro, Hyper-V
**Chose:** VMware Workstation Pro on Ayaulym's Windows laptop (main lab) and on Zhansaya's (identical backup lab); VMware Fusion Pro on Togzhan's Mac (Apple M2) for writing and testing the bash scripts only
**Why:** VMware already runs on all three of our laptops, so we learn one tool. Workstation Pro and Fusion Pro have been free since November 2024. Workstation gives Windows 11 the virtual TPM it requires, and its Virtual Network Editor sets the host-only subnet and turns DHCP off in one dialog. Hyper-V does not exist on a Mac.
**Cost:** the download needs a Broadcom account. The virtual TPM needs the ws01 VM to be encrypted, so its password must be written down and known to all three. A Mac with Apple Silicon runs only ARM guests, so Togzhan cannot run the full lab. Building the lab twice (main and backup) costs time, but if the main laptop fails on the defence day, the backup lab is ready, and every script is tested on two machines that are not its author's.

## Decision 2: host-only network, NAT only on the Linux node

**Date:** 22.12.2026
**Considered:** NAT only, bridged, host-only
**Chose:** VMnet1 as host-only 192.168.60.0/24 with VMware's DHCP off; srv01 also gets a NAT adapter
**Why:** the lab must work the same in the dormitory, at home and on campus; bridged depends on the outside network's DHCP and rules. Host-only does not depend on any outside network, and the host itself can reach srv01 over SSH. Only srv01 needs the internet (apt), so only srv01 got NAT. We picked 192.168.60.0/24 because it does not clash with typical home routers (192.168.0.x / 1.x) or with VMware's random default subnets.
**Cost:** the nodes cannot be reached from another physical machine, and Windows gets no updates. Fine for a lab; a real company needs a router with a gateway and controlled internet access.

## Decision 3: interface names are an argument, never hard-coded

**Date:** 27.12.2026
**Considered:** hard-code the interface names in the scripts; pass them as an argument
**Chose:** `setup-linux-node.sh <interface>` and `Setup-WindowsNode.ps1 -InterfaceAlias <name>`
**Why:** the same VM gets different names on different hypervisors: usually `ens33`/`ens34` in our VMware Workstation VMs, other names in Fusion on ARM, `enp0s8` in VirtualBox; Windows calls it `Ethernet0` in VMware and `Ethernet` in VirtualBox. Developing on a Mac and running on Windows means we hit this immediately.
**Cost:** one more thing to type; the README shows how to find the name first (`ip -br addr`, `Get-NetAdapter`).

## Decision 4: name resolution with hosts files, not a DNS server

**Date:** 27.12.2026
**Considered:** hosts files on both nodes; dnsmasq on srv01; NetBIOS/mDNS discovery
**Chose:** a managed block in `/etc/hosts` and in `C:\Windows\System32\drivers\etc\hosts`, written by the setup scripts
**Why:** two hosts with fixed addresses do not need a DNS server, which would add a service, a port and a failure mode (and clash with systemd-resolved on port 53). Discovery protocols work "sometimes", which is useless in a runbook. Re-running a setup script repairs the block.
**Cost:** does not scale: 15 workstations need real DNS and DHCP reservations. That is the first thing we would change for the real company.

## Decision 5: Samba file share, not an nginx page

**Date:** 27.12.2026
**Considered:** Samba share, nginx intranet page
**Chose:** Samba with three shares: `company` (all employees), `personal` (each user's own folder), `it` (admins only)
**Why:** shared files are the real daily need of a startup. The shares use the same groups as the accounts, which is exactly the "staff cannot do what admins can" demo, and they give the backup job real data.
**Cost:** Samba keeps its own password database (decision 10). SMB has a large attack surface, so we limited it: SMB3 minimum, no guest access, bound to the lab interface, firewalled to the lab subnet.

## Decision 6: Ubuntu Server 24.04 for srv01

**Date:** 27.12.2026
**Considered:** Ubuntu Server 24.04 LTS, Debian 12 (Togzhan already had a Debian VM), Ubuntu 26.04 LTS
**Chose:** Ubuntu Server 24.04 LTS
**Why:** the brief allows 24.04 or Debian 12; 26.04 is newer but not on that list. 24.04 has standard support until 2029, the installer creates the user and OpenSSH in one step, and our setup script configures the network with netplan, which Ubuntu uses and Debian does not.
**Cost:** Debian would need a second network branch (`/etc/network/interfaces`) in the setup script. Debian also skips sudo if a root password is set during install, which would break our scripts.

## Decision 7: Windows 11 Enterprise Evaluation for ws01

**Date:** 27.12.2026
**Considered:** Windows 11 Home, Pro, Education, Enterprise Evaluation
**Chose:** Windows 11 Enterprise Evaluation
**Why:** it is free and legal for 90 days, has everything Pro has (BitLocker, Group Policy, local users and groups management), and lets us create a local account without internet ("Domain join instead"), which our isolated network needs. Home lacks these tools; Pro and Education need a licence.
**Cost:** the evaluation expires after 90 days and cannot be activated; enough for the course, not for the company, which would buy Windows 11 Pro licences (see hardware-standard.md).

## Decision 8: group names employees and itadmins

**Date:** 27.12.2026
**Considered:** staff/admins (the brief's example), employees/itadmins
**Chose:** `employees` and `itadmins` on Linux, `Employees` and `ITAdmins` on Windows
**Why:** Ubuntu already has a system group `staff` (GID 50), and `admin` was Ubuntu's old sudo group. The brief also requires a user `admin`, and Ubuntu gives every user a private group with the same name, so a group `admin` would clash with it.
**Cost:** our names differ from the brief's wording, so we explain it here.

## Decision 9: which shell does which task

**Date:** 27.12.2026
**Considered:** bash on Linux and PowerShell on Windows; PowerShell 7 on both; bash on both (WSL/Git Bash)
**Chose:** bash for Linux tasks, PowerShell for Windows tasks; onboarding and inventory exist in both; the backup is bash; the extra disk check is PowerShell
**Why:** each task runs in the shell native to the system it manages. Linux accounts, cron and tar are files and text that bash drives directly. Windows accounts, NTFS permissions, the firewall and Task Scheduler are objects, and PowerShell 5.1 ships with every Windows, so nothing has to be installed. The backup is bash because the shared data lives on srv01.
**Cost:** onboarding and inventory are written twice and must stay in sync. One column definition for the inventory CSV (architecture.md) and the same argument names and exit codes keep them aligned.

## Decision 10: temporary passwords generated at run time

**Date:** 27.12.2026
**Considered:** password as an argument; password from a file; random password per run
**Chose:** a random 12-character password, printed once, expired immediately
**Why:** the brief forbids passwords in scripts, and an argument would stay in shell history. Linux `chage -d 0` and Windows `PasswordExpired = 1` force a change at first login. A second run never resets an existing password.
**Cost:** on Linux the Samba password is separate and is changed with `smbpasswd`. A real company would use a directory service with one password.

## Decision 11: backup with tar archives, hourly, keep 7

**Date:** 27.12.2026
**Considered:** backup with N copies; log cleanup; disk-space check
**Chose:** `/srv/share` → `/var/backups/share`, one `.tar.gz` per run, the newest 7 kept, cron every hour at minute 17
**Why:** losing shared files is the most expensive failure for a small company. One archive per copy is easy to count, prune and restore. The archive is read back before old copies are deleted, so a failed backup never removes good ones. Hourly because our VMs are not running at night.
**Cost:** each copy is full, and it sits on the same disk as the data, so it does not survive a dead disk. The real company needs an off-server copy.

## Decision 12: built-in Windows groups by SID

**Date:** 27.12.2026
**Considered:** names (`Administrators`, `Users`, `SYSTEM`); well-known SIDs
**Chose:** SIDs S-1-5-32-544, S-1-5-32-545, S-1-5-18
**Why:** on Russian-language Windows these groups are called «Администраторы», «Пользователи», «СИСТЕМА», and scripts using English names fail. SIDs are the same in every language.
**Cost:** the scripts are harder to read, so each SID is named in a comment.

## Decision 13: firewalls on, lab subnet only

**Date:** 27.12.2026
**Considered:** leave ufw off (Ubuntu default); turn it on
**Chose:** ufw on srv01 (deny incoming; SSH and Samba allowed from 192.168.60.0/24); on ws01 one rule allowing ping from the lab
**Why:** default-deny is standard for a server. Windows blocks inbound ping by default, which would break "each node pings the other by name".
**Cost:** one more thing to check when the network breaks, so it is a step in the network runbook.

## Decision 14: C:\CompanyTools locked down

**Date:** 27.12.2026
**Considered:** run the scheduled script from wherever the repository was copied; copy it to a protected folder
**Chose:** copy to `C:\CompanyTools`, inheritance off, Users read-only
**Why:** a new folder under `C:\` inherits "Authenticated Users: Modify". The disk check runs as SYSTEM, so if any user could edit the script, any user could run code as SYSTEM. Removing inheritance closes that.
**Cost:** after changing the script, Setup-WindowsNode.ps1 must be re-run to copy it again.

---

## Template

```
## Decision N: <short title>

**Date:**
**Considered:**
**Chose:**
**Why:**
**Cost:**
```
