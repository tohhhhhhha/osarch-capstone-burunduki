# Runbook 01 — Windows: a user cannot sign in to ws01

**Node:** ws01 (Windows)  **Written by:** Ayaulym Amangeldi  **Tested by:** not tested yet  **Last tested:** not tested yet

Covers the three ways a local account stops working: **disabled**, **locked out** (too many wrong passwords) or **password expired / forgotten**. Work from a session as `localadmin` (or any ITAdmins member). All commands are in an **elevated PowerShell**. Replace `aliya` with the affected username.

---

## 1. Symptom

The user reports one of these on the Windows sign-in screen:

| What they see | Usually means |
|---|---|
| "Your account has been disabled. Please see your system administrator." | disabled |
| "The referenced account is currently locked out and may not be logged on to." | locked out |
| "The user name or password is incorrect." although they are sure it is right | locked out, wrong keyboard layout (RU/EN), or forgotten password |
| "The user's password must be changed before signing in." and they do not know the old one | temporary password lost |

Ask: which username, exact message (photo is fine), when it last worked. Check the keyboard layout indicator on the sign-in screen first: a password typed in the Russian layout is a different password.

## 2. Confirm

```powershell
Get-CimInstance Win32_UserAccount -Filter "LocalAccount=True AND Name='aliya'" |
    Format-List Name, Disabled, Lockout, PasswordExpires, Status
Get-LocalUser -Name aliya | Format-List Name, Enabled, PasswordLastSet, PasswordExpires, LastLogon
```

Expected output **when the fault is present** — compare and pick the case:

| Case | `Disabled` | `Lockout` | `Status` | Go to |
|---|---|---|---|---|
| A. Disabled | `True` | `False` | `Degraded` | Fix A |
| B. Locked out | `False` | `True` | `Degraded` or `OK` | Fix B |
| C. Password problem | `False` | `False` | `OK` | Fix C |
| Account does not exist | `Get-LocalUser : User aliya was not found.` | | | Fix D |

Healthy account for comparison: `Disabled : False`, `Lockout : False`, `Status : OK`.

## 3. Fix

Do only the case you confirmed.

**Fix A — disabled**

```powershell
Enable-LocalUser -Name aliya
```

**Fix B — locked out**

```powershell
$u = [ADSI]"WinNT://$env:COMPUTERNAME/aliya,user"
$u.IsAccountLocked = $false
$u.SetInfo()
```

Then ask the user how it got locked. If they did not cause it, someone else is guessing the password: go to Escalate after fixing.

**Fix C — password lost or not working**

Set a new temporary password, typed by you, then force a change at next sign-in:

```powershell
$pw = Read-Host -AsSecureString -Prompt 'New temporary password for aliya'
Set-LocalUser -Name aliya -Password $pw
$u = [ADSI]"WinNT://$env:COMPUTERNAME/aliya,user"
$u.PasswordExpired = 1
$u.SetInfo()
```

Give the password to the user in person, not in a chat.

**Fix D — account missing**

Re-create it with the onboarding script (it does not touch existing data in `C:\CompanyData\Users\aliya`):

```powershell
cd C:\lab\osarch-capstone-burunduki\scripts\powershell
.\Onboard-User.ps1 -Username aliya -Role <developer|sales|management|admin>
```

## 4. Verify

1. Run the Confirm commands again. Expected: `Disabled : False`, `Lockout : False`, `Status : OK`.
2. Group membership is intact:
   ```powershell
   net user aliya
   ```
   Expected under "Local Group Memberships": `*Employees` and `*Users` (plus `*ITAdmins` and `*Administrators` for admins).
3. The user signs in at the Windows sign-in screen (Ctrl+Alt+Del → Other user → `.\aliya`) and sees their desktop. For Fix C they are asked to change the password first.
4. The user opens `C:\CompanyData\Users\aliya` in Explorer without an error.

## 5. Escalate

- The account locks again within minutes of Fix B → someone or something is trying passwords. Check `Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4740} -MaxEvents 5` (account lockout events; the "Caller Computer Name" says from where). Leave it disabled, tell the IT lead and management.
- `Enable-LocalUser` or `SetInfo()` fails with "Access is denied" → you are not elevated. Close PowerShell, reopen with Run as administrator, repeat.
- The user signs in but gets a temporary profile ("You've been signed in with a temporary profile") → this is a profile problem, not an account problem. Do not delete anything; escalate to the IT lead with a screenshot.
- Nobody can sign in, including `localadmin` → stop, this runbook does not apply. Escalate to the IT lead; restore the VM from the last snapshot if the lab must be up for a demo.

IT lead for this lab: Ayaulym Amangeldi, GitHub @aamangeldykyzyy-arch.