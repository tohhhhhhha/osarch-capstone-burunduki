# Deployment walkthrough

Deployment of the lab from empty VMware Workstation to a working state, done by **Ayaulym** on **her laptop (the main lab, Windows)**. Both machines were installed on 29.12.2026, the scripts and checks were run on 02.01.2027. The bash scripts and the README were written by Togzhan, so the Linux part was deployed by someone who did not write it. Zhansaya deployed the backup lab on her own laptop (see [build-log.md](build-log.md)).

| # | Step | Result | Screenshot | Problems hit |
|---|---|---|---|---|
| 1 | VMnet1 host-only 192.168.60.0/24, DHCP off | Done | - | VMnet1 had another subnet (192.168.192.0), changed it |
| 2 | srv01 installed, adapters NAT + VMnet1 | Done, 192.168.60.10 on ens34 | [srv01 IP](screenshots/ayau-srv01-ip.png) | The lab adapter is ens34, not ens37 |
| 3 | `setup-linux-node.sh ens34` finished | `[setup] Done` | [setup Linux](screenshots/ayau-setup-linux.png) | None |
| 4 | ws01 installed, adapter VMnet1, virtual TPM | Done, 192.168.60.21 | [ws01 IP](screenshots/ayau-ws01-ip.png) | The clock was one hour ahead, fixed the time zone |
| 5 | `Setup-WindowsNode.ps1` finished | `[setup] Done`, no errors | [setup Windows](screenshots/ayau-setup-windows.png) | Group descriptions were longer than the 48 characters Windows accepts, shortened them in the script before the run |
| 6a | Ping by name in both directions | 0% loss | [from ws01](screenshots/ayau-ping.png), [from srv01](screenshots/ayau-ping-linux.png) | None |
| 6b | `ssh admin@srv01` from ws01 | Connected | [SSH](screenshots/ayau-ssh.png) | None |
| 6c | `\\srv01\company` opened from ws01 as aliya | Read `test.txt`, created `from-aliya.txt` | [share](screenshots/ayau-share.png) | None |
| 6d | Staff denied, admin allowed | aliya: no access to `\\srv01\it` and `C:\CompanyData\IT`, cannot create a user. timur: both folders open, can create and delete a user | [aliya](screenshots/ayau-aliya-denied.png), [timur](screenshots/ayau-timur-allowed.png), [timur as admin](screenshots/ayau-timur-admin.png) | None |
| 7 | Onboarding aliya run twice on both nodes | No duplicate, exit code 0 | [Windows](screenshots/ayau-onboard-windows.png), [Linux](screenshots/ayau-onboard-linux.png) | None |
| 7b | First sign-in on ws01 forces a password change | Works | [password change](screenshots/ayau-password-change.png) | None |
| 8a | Inventory CSV from both nodes | Same header, a new row on each run | [Windows](screenshots/ayau-inventory-windows.png), [Linux](screenshots/ayau-inventory-linux.png) | None |
| 8b | Backup started on its own | cron started it at 20:17, archive `share-20270102-201701.tar.gz` | [backup](screenshots/ayau-backup-cron.png) | None |
| 8c | Disk check started on its own | Log entry at 19:04, status OK | [disk check](screenshots/ayau-disk-check.png) | None |
| 9 | Every script without arguments | Prints usage, exit code 2 | [Windows](screenshots/ayau-usage.png), [Linux](screenshots/ayau-usage-linux.png) | None |

## Evidence commands

```bash
# backup ran by itself: cron's own record, then our log and the archives
journalctl -u cron --since today | grep backup-share
sudo cat /var/log/company-backup.log
sudo ls -l /var/backups/share
```
```powershell
Get-ScheduledTaskInfo -TaskPath \Company\ -TaskName DiskSpaceCheck | Format-List LastRunTime, LastTaskResult, NextRunTime
Get-Content C:\CompanyData\Logs\disk-check.log -Tail 10
```

## Runbook test by another team

| Runbook | Tested by (team, name) | Date | Where they got stuck | What we changed |
|---|---|---|---|---|
| 01 Windows sign-in | not tested yet | | | |
| 02 Linux share | not tested yet | | | |
| 03 Network | not tested yet | | | |
