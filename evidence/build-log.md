# Build log

| Date | Who | What was done | Problems |
|---|---|---|---|
| 22.12.2026 | Tokha | Created the GitHub repository and folder structure, added the project overview to README | None |
| 22.12.2026 | Zhans | Configured VMnet1 (host-only, 192.168.60.0/24, DHCP off). Installed srv01: Ubuntu Server 24.04.4, 2 GB RAM, 2 cores, 25 GB disk. Set static IP 192.168.60.10 on ens34 and checked internet access through NAT on ens33 | The installer showed "Failed unmounting cdrom" on reboot. The system started normally afterwards |
| 29.12.2026 | Ayau | Updated VMware, set VMnet1 to 192.168.60.0/24 with DHCP off. Installed ws01 (Windows 11 Enterprise Evaluation, 192.168.60.21) and srv01 (Ubuntu Server 24.04.4, 192.168.60.10). Checked ping by name in both directions and SSH as admin | VMnet1 had a different subnet (192.168.192.0), changed it. Clock on ws01 was one hour ahead, fixed the time zone. ws01 could not resume from suspend because the laptop ran out of memory, restarted the laptop |
| 01.01.2027 | Zhans | Uploaded the backup script. Finished ws01 on the backup lab (name, static IP 192.168.60.21, time zone), created the admin user on srv01, checked ping by name in both directions and SSH as admin | ws01 still had its default name DESKTOP-23LOI4K, renamed it |
| 01.01.2027 | Zhans | Ran setup-linux-node.sh on srv01 of the backup lab twice (the second run changed nothing), ran the backup by hand and checked that cron started it on its own at 23:17 | None |
| 01.01.2027 | Zhans | Ran setup-linux-node.sh twice on srv01 of the backup lab, checked the backup by hand and by cron at 23:17, opened the company share from ws01 and wrote a file to it | None |
| 02.01.2027 | Ayau | Main lab, ws01: ran Setup-WindowsNode.ps1, created aliya (staff) and timur (admin), ran the inventory twice, checked that the disk check started on its own | Group descriptions were longer than the 48 characters Windows accepts, shortened them in the script before the run |
| 02.01.2027 | Ayau | Main lab, srv01: ran setup-linux-node.sh, created aliya and timur, ran the inventory twice, checked that cron started the backup on its own at 20:17 | None |
| 02.01.2027 | Ayau | Main lab, rights: aliya opened the company share from ws01 and was denied the IT folders, timur opened them and could create a user | None |
