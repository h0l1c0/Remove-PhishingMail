# Remove-PhishingMail

PowerShell tool for IR/SOC teams to search and delete phishing emails from all Exchange mailboxes.

## Features

- Search by sender, subject, attachment name/extension, or custom KQL
- Preview affected mailboxes before deletion
- SoftDelete (recoverable) or HardDelete (permanent)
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
# Run from Exchange Management Shell (no parameters needed — EMS already connected):
Set-ExecutionPolicy Bypass -Scope Process -Force
.\Remove-PhishingMail.ps1

# From any host with Exchange Tools — specify your Exchange server:
.\Remove-PhishingMail.ps1 -ExchangeServer "mail.corp.local"

# If -ExchangeServer is omitted, the script will prompt for it interactively.

# Optional: custom log path
.\Remove-PhishingMail.ps1 -LogPath "D:\IR-Logs\incident-2026.log"
```

### Search options

| # | Option | Input example | Generated KQL |
|---|--------|---------------|---------------|
| 1 | By sender email | `evil@phish.com` | `From:"evil@phish.com"` |
| 1 | By sender domain | `phish.com` | `From:*@phish.com` |
| 2 | By subject | `Urgent: Verify your account` | `Subject:"Urgent: Verify your account"` |
| 3 | Sender + Subject | combined | `From:"x" AND Subject:"y"` |
| 4 | By attachment name | `invoice.pdf` | `Attachment:"invoice.pdf"` |
| 4 | By attachment extension | `.exe` | `AttachmentExtension:.exe` |
| 5 | Custom KQL | any | passed as-is |

See [KQL_GUIDE.md](KQL_GUIDE.md) for full query syntax and examples.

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

For 500+ mailboxes use ComplianceSearch (New-MailboxSearch) — runs in background, no direct load on Exchange.

## Log format

```
[2026-06-11 23:20:38] [INFO]    Session started by Administrator on DC
[2026-06-11 23:20:39] [INFO]    Query: Attachment:"invoice_march.zip"
[2026-06-11 23:22:28] [INFO]    Found 3 emails in 3 mailboxes
[2026-06-11 23:23:22] [ACTION]  Starting deletion: HardDelete (permanent)
[2026-06-11 23:23:23] [SUCCESS] DELETED from Test User 1 (1 items)
[2026-06-11 23:23:23] [SUCCESS] DELETED from Test User 2 (1 items)
[2026-06-11 23:23:24] [ACTION]  Done: 3 OK, 0 FAILED
```

## References

- [NIST SP 800-61r2 — Computer Security Incident Handling Guide](https://nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-61r2.pdf)
- [Microsoft: Search and delete phishing email](https://learn.microsoft.com/en-us/purview/ediscovery-search-for-and-delete-email-messages)
- [Search-Mailbox cmdlet reference](https://learn.microsoft.com/en-us/powershell/module/exchange/search-mailbox)
