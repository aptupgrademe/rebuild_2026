# 04_powershell

PowerShell scripts that configure the Windows Server / Active Directory side
of this homelab -- the counterpart to Terraform (VMs) and Ansible
(Debian/Ubuntu). Windows Server VMs (`HP1-dc01`, `HP2-dc02`) are configured
manually otherwise (see `02_ansible/README.md` for why they're excluded from
Ansible), so scripts here are the "as code, re-runnable after a reinstall"
record of what was set up by hand, not something run automatically.

## Scripts

| Script | Purpose |
|---|---|
| [`Map-SharedDriveGPO.ps1`](Map-SharedDriveGPO.ps1) | Creates/updates a GPO mapping `Z:` to `\\192.168.10.56\shared` (`HP3-smb01`) for every domain user at logon |

## Usage

Run on `HP1-dc01` (or whichever DC holds the PDC emulator role), as a Domain
Admin, in an elevated PowerShell session:

```powershell
.\Map-SharedDriveGPO.ps1
```

Safe to re-run -- recreates the GPO only if missing, always rewrites the
drive-map preference to the same state. That's the point of keeping it here:
after a DC rebuild, this one command gets the Z: mapping back instead of
re-clicking through Group Policy Management Console from memory.

## Known limitation: shared credentials, not per-user auth

`HP3-smb01` runs Samba as a **standalone server** (`security = user`, see
`01_terraform/vms_hp3.tf`), not joined to the domain. It only has one SMB
account, `raphael`. This script maps `Z:` for every domain user, but the
underlying share only ever authenticates as that one account -- every user
gets prompted for the `raphael` Samba credentials the first time they
connect, not their own domain login.

The script deliberately does **not** embed that password into the GPO.
Group Policy Preferences' credential field (`cpassword`) uses an AES key
Microsoft published in the GPP schema documentation itself -- anyone with
read access to SYSVOL (any domain user, by default) can decrypt it in
seconds. A domain-wide GPO is exactly the wrong place to store a password.

If real per-user access is needed later without a shared credential, the
fix belongs on the Samba side -- join `HP3-smb01` to the domain
(`security = ads`) so it authenticates actual domain accounts individually
-- not a GPO-side workaround.

Not embedding the password in the GPO doesn't make the exposure disappear,
it just moves it: the first time a user connects and ticks "Remember my
credentials" at the Windows prompt, that password lands in **their
Windows Credential Manager vault** on that PC (DPAPI-protected, tied to
their Windows login -- not domain-wide, not synced elsewhere). In
practice the `raphael` password ends up cached on every PC where someone
does this, readable by anyone who can act as that Windows user on that
machine. There's no way to map a shared drive for multiple people without
*some* copy of a credential ending up somewhere; the domain-wide GPO
(readable by any authenticated domain user by default) is simply a much
larger blast radius than one person's local credential vault.

## Status

Written but **not verified against the live domain controller** -- the
machine this was authored from had no working remote PowerShell session to
`HP1-dc01` (WinRM port 5985 was reachable, but NTLM auth failed locally on
an MD4/OpenSSL incompatibility, unrelated to the DC itself). Run it once and
confirm the printed GPO name and link target before trusting it blindly.
