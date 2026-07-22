<#
.SYNOPSIS
    Idempotently creates/updates a Group Policy Object that maps network
    drive Z: to \\192.168.10.56\shared (HP3-smb01) for every domain user at
    logon, via Group Policy Preferences (Drive Maps).

.DESCRIPTION
    Run on HP1-dc01 (or whichever DC currently holds the PDC emulator role)
    with Domain Admin rights and the GroupPolicy + ActiveDirectory PowerShell
    modules available (both ship with the AD DS / GPMC features already
    installed on the domain controller).

    Safe to re-run: the GPO is only created if it doesn't already exist, and
    Drives.xml is always rewritten to match the state below -- this is the
    "for a possible reinstall" version of the one-off setup done manually
    the first time.

.NOTES
    KNOWN LIMITATION -- read before relying on this:

    HP3-smb01's Samba server is a standalone server (security = user), not
    domain-joined -- see 01_terraform/vms_hp3.tf and the Samba setup notes.
    It only knows one SMB account: "raphael". Every domain user this GPO
    maps Z: for will still hit a Windows credential prompt the first time
    they access it, and must enter raphael's Samba credentials -- not their
    own domain credentials -- for the mapping to actually connect.

    This script deliberately does NOT embed that password into the GPO.
    Group Policy Preferences' credential field (cpassword) is "encrypted"
    with a single AES key Microsoft published in the GPP schema
    documentation -- anyone with read access to SYSVOL can decrypt it in
    seconds. A domain-wide GPO is exactly the wrong place for a password.

    If true per-user access (no shared password) is needed later, the fix
    belongs on the Samba side: join HP3-smb01 to the domain
    (security = ads) so it can authenticate real domain accounts
    individually, instead of solving it here with a stored credential.

    Also note: entering the raphael credentials once and ticking "Remember
    my credentials" at the Windows prompt does NOT avoid the exposure this
    script avoids -- it just moves it. Windows saves it into that user's
    Credential Manager vault (DPAPI-protected, tied to their Windows login)
    on that one PC. Not domain-wide, not synced -- but it does mean the
    raphael password ends up cached on every PC where someone does this,
    readable by anyone who can act as that Windows user on that machine.

.NOTES
    Untested against the live domain controller as of writing (no working
    remote PowerShell session was available from the machine that authored
    this script -- see 04_powershell/README.md). Run it once with
    -WhatIf-style caution the first time: check the printed GPO name/link
    target before trusting it blindly.
#>

[CmdletBinding()]
param(
    [string]$GpoName     = 'Map Z Drive - HP3-smb01 Shared',
    [string]$SharePath   = '\\192.168.10.56\shared',
    [string]$DriveLetter = 'Z',
    [string]$DomainDN # e.g. "DC=home,DC=arpa" -- defaults to the current domain if omitted
)

Import-Module GroupPolicy -ErrorAction Stop
Import-Module ActiveDirectory -ErrorAction Stop

$domain = Get-ADDomain
if (-not $DomainDN) {
    $DomainDN = $domain.DistinguishedName
}

# -----------------------------------------------------------------------------
# STEP 1: Create the GPO if it doesn't already exist
# -----------------------------------------------------------------------------
$gpo = Get-GPO -Name $GpoName -ErrorAction SilentlyContinue
if (-not $gpo) {
    Write-Host "Creating GPO '$GpoName'..."
    $gpo = New-GPO -Name $GpoName `
        -Comment "Maps $DriveLetter`: to $SharePath for every domain user at logon (Drive Maps preference). Managed by 04_powershell/Map-SharedDriveGPO.ps1 in rebuild_2026 -- re-run that script after a DC rebuild instead of recreating this by hand."
} else {
    Write-Host "GPO '$GpoName' already exists (Id $($gpo.Id)) -- reusing it."
}


# -----------------------------------------------------------------------------
# STEP 2: Write the Drive Maps preference (Drives.xml) into the GPO's SYSVOL folder
# -----------------------------------------------------------------------------
# Group Policy Preferences has no first-class PowerShell cmdlet (unlike the
# registry-based settings New-GPRegistryValue covers) -- GPP items are just
# XML files under the GPO's own SYSVOL folder, in the schema below.
$sysvolPreferencesPath = "\\$($domain.DNSRoot)\SYSVOL\$($domain.DNSRoot)\Policies\{$($gpo.Id)}\User\Preferences\Drives"
$drivesXmlPath = Join-Path $sysvolPreferencesPath 'Drives.xml'

New-Item -Path $sysvolPreferencesPath -ItemType Directory -Force | Out-Null

# A fixed uid keeps re-runs from creating a second, duplicate drive-map entry
# inside the same Drives.xml -- GPP identifies entries by this GUID, not by
# drive letter.
$driveUid  = '{B6A2C1F0-5D3E-4B7A-9C1D-2E8F4A6B9C10}'
$timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')

$drivesXml = @"
<?xml version="1.0" encoding="utf-8"?>
<Drives clsid="{8FDDCC1A-0C3C-43cd-A6B4-71A6DF20DA8C}">
  <Drive clsid="{935D1B74-9CB8-4e3c-9914-7DD559B7A417}" name="$DriveLetter`:" status="$DriveLetter`:" image="2" changed="$timestamp" uid="$driveUid">
    <Properties action="U" thisDrive="NOCHANGE" allDrives="NOCHANGE" userName="" path="$SharePath" label="Shared" persistent="1" useLetter="1" letter="$DriveLetter"/>
  </Drive>
</Drives>
"@

Set-Content -Path $drivesXmlPath -Value $drivesXml -Encoding UTF8
Write-Host "Wrote $drivesXmlPath"


# -----------------------------------------------------------------------------
# STEP 3: Link the GPO to the domain root (applies to every user, every OU)
# -----------------------------------------------------------------------------
$alreadyLinked = (Get-GPInheritance -Target $DomainDN).GpoLinks |
    Where-Object { $_.DisplayName -eq $GpoName }

if (-not $alreadyLinked) {
    Write-Host "Linking '$GpoName' to $DomainDN..."
    New-GPLink -Name $GpoName -Target $DomainDN -LinkEnabled Yes | Out-Null
} else {
    Write-Host "'$GpoName' is already linked to $DomainDN."
}

Write-Host ""
Write-Host "Done. $DriveLetter`: -> $SharePath applies on next logon (or 'gpupdate /force' on a client to apply immediately)."
Write-Host "Reminder: users will be prompted for the 'raphael' Samba credentials on first connect -- see this script's KNOWN LIMITATION note."
