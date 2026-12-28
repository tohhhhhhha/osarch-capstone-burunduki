# Build log

| Date | Who | What was done | Problems |
|---|---|---|---|
| 22.12.2026 | Tokha | Created the GitHub repository and folder structure, added the project overview to README | None |
| 22.12.2026 | Zhans | Configured VMnet1 (host-only, 192.168.60.0/24, DHCP off). Installed srv01: Ubuntu Server 24.04.4, 2 GB RAM, 2 cores, 25 GB disk. Set static IP 192.168.60.10 on ens34 and checked internet access through NAT on ens33 | The installer showed "Failed unmounting cdrom" on reboot. The system started normally afterwards |
| 29.12.2026 | Ayau | Updated VMware, set VMnet1 to 192.168.60.0/24 with DHCP off. Installed ws01 (Windows 11 Enterprise Evaluation, 192.168.60.21) and srv01 (Ubuntu Server 24.04.4, 192.168.60.10). Checked ping by name in both directions and SSH as admin | VMnet1 had a different subnet (192.168.192.0), changed it. Clock on ws01 was one hour ahead, fixed the time zone. ws01 could not resume from suspend because the laptop ran out of memory, restarted the laptop |
