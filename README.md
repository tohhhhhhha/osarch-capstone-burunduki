# osarch-capstone-burunduki

Virtual lab for a 15-person Almaty startup: one Windows 11 node, one Ubuntu Server node and a private network between them. User onboarding, inventory and backup are automated with PowerShell and bash.

Status: in progress, started 22.12.2026

## Team and roles

| Member | GitHub | Responsible for |
|---|---|---|
| Togzhan | @tohhhhhhha | Repository, README, Ubuntu node, bash onboarding and inventory, Linux runbook |
| Ayaulym | @aamangeldykyzyy-arch | Windows node, PowerShell onboarding and inventory, Windows runbook |
| Zhansaya | @kimtteyo | Main lab machine, network design, hardware standard, backup script, network runbook |

## Planned environment

| Host | OS | IP | Mask | Gateway | DNS |
|---|---|---|---|---|---|
| srv01 | Ubuntu Server 24.04 | 192.168.60.10 | 255.255.255.0 | none on the lab network | hosts file |
| ws01 | Windows 11 Enterprise Evaluation | 192.168.60.21 | 255.255.255.0 | none | hosts file |

## Repository

- `docs/`: architecture, hardware standard, decision log
- `scripts/`: PowerShell and bash scripts
- `runbooks/`: instructions for three failures
- `evidence/`: deployment walkthrough, build log, screenshots

## How to deploy

Hypervisor: **VMware Workstation Pro** on a Windows laptop (the defence machine). It is free for personal and educational use; download the current version from the Broadcom Support Portal with a free Broadcom account, no licence key needed. Why VMware and not VirtualBox: see decisions.md, decision 1.

You need: a laptop with 16 GB RAM, ~100 GB free disk, hardware virtualisation enabled in BIOS; the **Ubuntu Server 24.04 LTS (amd64)** ISO and the **Windows 11 Enterprise Evaluation (x64)** ISO (free, 90 days, from the Microsoft Evaluation Center). Time: about 1.5 hours, mostly OS installs.

Interface names depend on the hypervisor (VMware: usually `ens33`/`ens37` on Linux, `Ethernet0` on Windows), so every script takes the interface as an argument. Always check the real name first, as shown below.

### 1. Host-only network (on the host, once)

1. VMware Workstation → **Edit → Virtual Network Editor** → **Change Settings** (confirm the admin prompt).
2. Select **VMnet1** (type *Host-only*).
3. **Subnet IP** `192.168.60.0`, **Subnet mask** `255.255.255.0`.
4. **Untick** *Use local DHCP service to distribute IP address to VMs*. Leave *Connect a host virtual adapter to this network* ticked.
5. **Apply** → **OK**.

Check on the host (PowerShell): `ipconfig` lists *VMware Network Adapter VMnet1* with `192.168.60.1`.

### 2. srv01 — create and install

1. **File → New Virtual Machine** → **Typical** → **I will install the operating system later** (this avoids VMware's *Easy Install*, which would pick the user name itself) → Guest OS **Linux**, version **Ubuntu 64-bit** → name `srv01` → disk **20 GB** → **Customize Hardware**:
   - **Memory** 1536 MB, **Processors** 1
   - **New CD/DVD** → *Use ISO image file* → the Ubuntu Server ISO
   - **Network Adapter** → **NAT** (internet for `apt`)
   - **Add… → Network Adapter** → **Custom: Specific virtual network → VMnet1 (Host-only)**
   - **Close** → **Finish**.
2. Power on and install Ubuntu Server with the defaults, except:
   - server name: `srv01`; **username: `admin`**
   - tick **Install OpenSSH server**
   - leave the second network interface as it is (it shows no address; the script configures it).
3. Reboot, log in as `admin`.

### 3. srv01 — run the setup

Run this **in the VM console**, not over SSH: the script changes the network and an SSH session could drop half-way.

```bash
ip -br addr                        # the lab interface is the one WITHOUT an address, e.g. ens37
sudo apt update && sudo apt install -y git
git clone https://github.com/tohhhhhhha/osarch-capstone-burunduki.git ~/osarch-capstone-burunduki
cd ~/osarch-capstone-burunduki/scripts/bash
chmod +x *.sh
sudo ./setup-linux-node.sh ens37   # use the name you found above
```

When asked, set a Samba password for `admin`.

Check: `ip -br addr show ens37` shows `192.168.60.10/24`, and `systemctl is-active smbd ssh` shows `active active`. From now on you can work from the host over SSH (`ssh admin@192.168.60.10`), where copy and paste work.

Take a snapshot: **VM → Snapshot → Take Snapshot…** → `after-setup`.

### 4. ws01 — create and install

1. **File → New Virtual Machine** → **Typical** → **I will install the operating system later** → Guest OS **Microsoft Windows**, version **Windows 11 x64** → name `ws01`.
2. **Encryption Information** (Windows 11 needs a virtual TPM, and VMware requires the VM to be encrypted for it): choose *Only the files needed to support a TPM are encrypted*, set a password and **write it down** — VMware asks for it when the VM is opened on another machine.
3. Disk **64 GB** → **Customize Hardware**:
   - **Memory** 4096 MB, **Processors** 2
   - **New CD/DVD** → *Use ISO image file* → the Windows 11 Enterprise Evaluation ISO
   - **Network Adapter** → **Host-only** (VMnet1). No other adapter: ws01 has no internet (decision 2).
   - check that **Trusted Platform Module** is in the list; if not, **Add… → Trusted Platform Module**
   - **Close** → **Finish**.
4. Power on, press a key at *Press any key to boot from CD or DVD*, install **Windows 11 Enterprise Evaluation**. When setup asks you to sign in, choose **Sign-in options → Domain join instead** and create the local account **`localadmin`** (Enterprise allows this without internet).
5. **VM → Install VMware Tools** → in Windows open the CD drive → `setup64.exe` → *Typical* → reboot. This enables copy and paste between the host and ws01.

### 5. ws01 — get the scripts and run the setup

Open **PowerShell as administrator** (Start → type `PowerShell` → *Run as administrator*):

```powershell
Get-NetAdapter                     # note the adapter name, in VMware usually "Ethernet0"
# temporary address, so we can reach srv01 before the setup has run:
New-NetIPAddress -InterfaceAlias Ethernet0 -IPAddress 192.168.60.21 -PrefixLength 24
ping 192.168.60.10
mkdir C:\lab
scp -r admin@192.168.60.10:~/osarch-capstone-burunduki C:\lab\
cd C:\lab\osarch-capstone-burunduki\scripts\powershell
Set-ExecutionPolicy -Scope Process Bypass
.\Setup-WindowsNode.ps1 -InterfaceAlias Ethernet0
Restart-Computer
```

Take a snapshot of ws01 too: **VM → Snapshot → Take Snapshot…** → `after-setup`.

### Developing on a Mac with Apple Silicon (VMware Fusion)

Fusion on an M-series Mac runs **ARM** guests only, so it cannot run the x86 Windows 11 / Ubuntu VMs of the defence lab. It is fine for writing and testing the bash scripts:

1. Use the ARM image: `ubuntu-24.04.x-live-server-arm64.iso`.
2. Fusion → **Settings → Network → +** → a new custom network: untick *Allow virtual machines on this network to connect to external networks*, tick *Connect Macs to this network*, untick *Provide addresses on this network via DHCP*, **Subnet IP** `192.168.60.0`, **Subnet mask** `255.255.255.0` → **Apply**.
3. VM → **Settings → Add Device → Network Adapter** → that custom network (keep the first adapter on *Share with my Mac* for internet).
4. Then steps 2–3 above as usual; the interface name will differ (`ip -br addr`).
