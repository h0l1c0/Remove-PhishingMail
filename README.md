# Remove-PhishingMail

PowerShell tool for IR/SOC teams to search and delete phishing emails from all Exchange mailboxes.

## Features

- Search by sender, subject, or custom KQL query
- Preview affected mailboxes before deletion
- SoftDelete (recoverable) or HardDelete (permanent)
- Auto-detects available method: `Search-Mailbox` or `ComplianceSearch`
- Full audit log of every action with timestamps
- Works on Exchange On-Premises (2013 / 2016 / 2019)

## Requirements

### Exchange roles (assign once, org admin only)
```powershell
New-ManagementRoleAssignment -Role "Mailbox Search" -SecurityGroup "IR-Team"
New-ManagementRoleAssignment -Role "Mailbox Import Export" -SecurityGroup "IR-Team"
```
Reopen Exchange Management Shell after assigning roles.

### Environment
- Exchange Management Shell **or** remote PS session to Exchange
- PowerShell 5.1+

## Usage

```powershell
# Run from Exchange Management Shell:
Set-ExecutionPolicy Bypass -Scope Process -Force
.\Remove-PhishingMail.ps1

# Optional: specify Exchange server
.\Remove-PhishingMail.ps1 -ExchangeServer "mail.corp.local"

# Optional: custom log path
.\Remove-PhishingMail.ps1 -LogPath "D:\IR-Logs\incident-2026.log"
```

### Search options

| Option | Example |
|--------|---------|
| By sender domain | `phish.com` |
| By sender email | `noreply@evil.com` |
| By subject | `Urgent: Verify your account` |
| Sender + Subject | Combined search |
| Custom KQL | `From:evil.com AND Received:2026-06-04` |

### Flow

```
1. Select search criteria
2. Script scans all UserMailbox + SharedMailbox
3. Preview table: which mailboxes, how many emails
4. Choose: SoftDelete / HardDelete / Cancel
5. Type YES to confirm
6. Results logged to C:\IR-Logs\
```

## Security

**The script itself has no access controls** — security must be enforced at the infrastructure level:

| Layer | Implementation |
|-------|---------------|
| File access | NTFS ACL — only IR-Team group can read/execute |
| Code integrity | Sign with corporate code-signing certificate (`Set-AuthenticodeSignature`) |
| Exchange RBAC | Roles assigned to group, not individuals; revoke after incident |
| Network | Exchange PowerShell endpoint restricted to jump server IP |
| Audit | All actions logged; protect `C:\IR-Logs\` with SACL |

> **Do not** store credentials in the script.  
> **Do not** grant `Mailbox Import Export` permanently — assign for incident duration only.

## Performance

Tested on Exchange 2019 with 6 mailboxes:

| Metric | Result |
|--------|--------|
| Scan time | ~3.5s per mailbox |
| CPU impact | +2% |
| RAM impact | None |

For 500+ mailboxes use `ComplianceSearch` fallback (runs in background, no direct load on Exchange).

## Log format

```
[2026-06-04 10:23:11][INFO]    Session started by soc-analyst on JUMP01
[2026-06-04 10:23:12][INFO]    Query: From:"noreply@phish.com"
[2026-06-04 10:23:45][INFO]    Found 47 emails in 12 mailboxes
[2026-06-04 10:23:51][ACTION]  Deleting (SoftDelete): From:"noreply@phish.com"
[2026-06-04 10:24:03][SUCCESS] Deleted from John Smith (4 items)
[2026-06-04 10:24:05][SUCCESS] Deleted from Jane Doe (3 items)
[2026-06-04 10:24:31][ACTION]  Result: 12 OK, 0 FAILED
```

## References

- [NIST SP 800-61r2 — Computer Security Incident Handling Guide](https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-61r2.pdf)
- [Microsoft: Search and delete phishing email](https://learn.microsoft.com/en-us/purview/ediscovery-search-for-and-delete-email-messages)
- [Search-Mailbox cmdlet reference](https://learn.microsoft.com/en-us/powershell/module/exchange/search-mailbox)
