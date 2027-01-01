# Runbook 03 — Network: ws01 and srv01 cannot reach each other

**Nodes:** both, plus VMware Workstation on the host  **Written by:** Zhansaya Azat  **Tested by:** not tested yet  **Last tested:** not tested yet

Work through the layers **in order** — cable, address, name, firewall — and stop at the first one that is wrong. Each layer has its own confirm/fix pair. The correct values are in `docs/architecture.md`:

| Host | Interface | IP / prefix | Name |
|---|---|---|---|
| srv01 | `ens34` (2nd network adapter, VMnet1 host-only) | 192.168.60.10/24 | srv01 |
| ws01 | `Ethernet0` (network adapter, VMnet1 host-only) | 192.168.60.21/24 | ws01 |

If your interface names differ, use the ones in `docs/architecture.md` / `ip -br addr` / `Get-NetAdapter`.

---

## 1. Symptom

- On ws01: `ping srv01` gives `Request timed out`, `Destination host unreachable` or `Ping request could not find host srv01`
- `ssh admin@srv01` hangs or says `Could not resolve hostname srv01`
- `\\srv01\company` gives 0x80070035 "The network path was not found"

## 2. Confirm

Run these four checks. The first one that shows the fault output is the layer to fix.

**Check 1 — the virtual cable (on the host, VMware Workstation)**
For **both** VMs: select the VM → **VM → Settings** → the network adapter on VMnet1.

| Fault present | Healthy |
|---|---|
| *Connected* unticked, or the adapter attached to NAT / Bridged / another VMnet | srv01 2nd adapter: *Custom: VMnet1 (Host-only)*; ws01 adapter: *Host-only* (= VMnet1); *Connected* and *Connect at power on* ticked |

In the guest, a disconnected cable shows as:

```bash
# srv01
ip -br link show ens34
# fault: ens34    DOWN   ...  <NO-CARRIER,BROADCAST,MULTICAST,UP>
```
```powershell
# ws01
Get-NetAdapter -Name Ethernet0 | Format-Table Name, Status
# fault: Ethernet0  Disconnected
```

**Check 2 — the addresses**

```bash
# srv01
ip -br addr show ens34
```
```powershell
# ws01
Get-NetIPAddress -InterfaceAlias Ethernet0 -AddressFamily IPv4 | Format-Table IPAddress, PrefixLength, PrefixOrigin
```

| Fault present | Healthy |
|---|---|
| no address, a `169.254.x.x` address, a different address, or a different prefix length | srv01 `192.168.60.10/24`, ws01 `192.168.60.21` with `PrefixLength 24`, `PrefixOrigin Manual` |

**Check 3 — by address (skips names and tells you if names are the problem)**

```powershell
# ws01
ping 192.168.60.10
```
If this works but `ping srv01` does not, the problem is the name: Check 4a. If this also fails while checks 1–2 are healthy: Check 4b.

**Check 4a — names**

```bash
# srv01
getent hosts ws01        # healthy: 192.168.60.21  ws01.lab.internal ws01
```
```powershell
# ws01
Select-String -Path C:\Windows\System32\drivers\etc\hosts -Pattern 'srv01'
# healthy: ...:192.168.60.10 srv01.lab.internal srv01
```
Fault: no line, or a line with a wrong address.

**Check 4b — firewalls**

```bash
# srv01
sudo ufw status
```
Healthy: `Status: active` with `22/tcp ALLOW 192.168.60.0/24` and `Samba ALLOW 192.168.60.0/24`. Fault: a `DENY` rule for 192.168.60.x, or the two ALLOW lines missing.

```powershell
# ws01
Get-NetFirewallRule -Name LAB-ICMPv4-In | Format-Table Name, Enabled, Action
```
Healthy: `LAB-ICMPv4-In  True  Allow`. Fault: not found, or `Enabled False` (srv01 → ws01 ping fails, ws01 → srv01 still works).

## 3. Fix

Fix only the layer that failed, then go to Verify. If Verify fails, come back to Check 1.

**Layer 1 — cable / adapter:** in VMware Workstation select the VM → **VM → Settings** → the network adapter → **Network connection**: srv01 2nd adapter *Custom: VMnet1*, ws01 *Host-only* → tick **Connected** and **Connect at power on** → **OK**. This works while the VM runs. Then:

```bash
sudo netplan apply              # srv01
```
```powershell
Restart-NetAdapter -Name Ethernet0  # ws01
```

**Layer 2 — address:** re-run the node's setup script; it puts back the correct static address and changes nothing else that is correct.

```bash
# srv01
cd ~/osarch-capstone-burunduki/scripts/bash
sudo ./setup-linux-node.sh ens34
```
```powershell
# ws01, elevated
cd C:\lab\osarch-capstone-burunduki\scripts\powershell
.\Setup-WindowsNode.ps1 -InterfaceAlias Ethernet0
```

If the repository is not available on ws01, set the address by hand:

```powershell
Get-NetIPAddress -InterfaceAlias Ethernet0 -AddressFamily IPv4 | Remove-NetIPAddress -Confirm:$false
New-NetIPAddress -InterfaceAlias Ethernet0 -IPAddress 192.168.60.21 -PrefixLength 24
```

**Layer 4a — names:** re-run the setup script on the node with the wrong hosts file (commands above). It rewrites only the block between `# BEGIN lab hosts` and `# END lab hosts`.

**Layer 4b — firewall:**

```bash
# srv01: remove a wrong rule, re-add the right ones
sudo ufw status numbered
sudo ufw delete <number of the DENY rule>
sudo ufw allow from 192.168.60.0/24 to any port 22 proto tcp
sudo ufw allow from 192.168.60.0/24 to any app Samba
```
```powershell
# ws01
Enable-NetFirewallRule -Name LAB-ICMPv4-In
# or, if it does not exist, re-run Setup-WindowsNode.ps1
```

## 4. Verify

All four must pass:

```powershell
# ws01
ping srv01                                  # Reply from 192.168.60.10
Test-NetConnection srv01 -Port 445          # TcpTestSucceeded : True
ssh admin@srv01 hostname                    # srv01
```
```bash
# srv01
ping -c 3 ws01                              # 3 received, 0% packet loss
```

Then a user opens `\\srv01\company` in Explorer.

## 5. Escalate

- Checks 1–4 are all healthy and ping by address still fails → capture traffic to see whether packets arrive: on srv01 `sudo tcpdump -ni ens34 icmp` while ws01 pings. Nothing arrives → the VMware network itself: on the host, **Edit → Virtual Network Editor** → **VMnet1** must be *Host-only*, subnet `192.168.60.0`, mask `255.255.255.0`, *Use local DHCP service* unticked. If it was changed, click **Change Settings**, set it back, **Apply**; if it is broken, **Restore Defaults** and set VMnet1 again (this resets all VMware networks, so recheck both VMs, Layer 1).
- On the host, `ipconfig` does not show *VMware Network Adapter VMnet1* with `192.168.60.1` → in the Virtual Network Editor tick *Connect a host virtual adapter to this network* for VMnet1 → **Apply**.
- Interface names differ (not `ens34` / `Ethernet0`) after VM changes → `ip -br addr` / `Get-NetAdapter` show the real name; use it in the setup command and update architecture.md.
- Anything else → escalate with the output of all four checks.

IT lead for this lab: Zhansaya Azat, GitHub @kimtteyo.
