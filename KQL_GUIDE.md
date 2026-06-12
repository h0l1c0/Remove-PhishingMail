# KQL Query Guide — Exchange Search-Mailbox

Exchange uses **Keyword Query Language (KQL)** for `Search-Mailbox -SearchQuery`.  
This guide covers syntax, operators, and ready-made templates for phishing IR.

---

## Syntax basics

```
Field:value
Field:"exact phrase"
Field1:value AND Field2:value
Field1:value OR Field2:value
NOT Field:value
(condition1) AND (condition2)
```

Wildcards: `*` supported at end of word (`phish*`), not at beginning.

---

## Fields reference

### Sender / Recipient

| Query | Matches |
|-------|---------|
| `From:"evil@phish.com"` | exact sender address |
| `From:*@phish.com` | any address from domain |
| `From:phish*` | sender starting with "phish" |
| `To:"victim@corp.com"` | specific recipient |
| `CC:"user@corp.com"` | CC field |

### Subject

| Query | Matches |
|-------|---------|
| `Subject:"verify your account"` | exact phrase in subject |
| `Subject:urgent` | single word |
| `Subject:invoice*` | starts with "invoice" |

### Attachments

| Query | Matches |
|-------|---------|
| `Attachment:"invoice.pdf"` | exact filename |
| `Attachment:invoice*` | filename starting with "invoice" |
| `AttachmentExtension:.exe` | all .exe attachments |
| `AttachmentExtension:.zip` | all .zip attachments |
| `AttachmentExtension:.js` | all .js attachments |
| `HasAttachment:true` | any email with attachment |

Common malicious extensions: `.exe .dll .bat .cmd .vbs .js .ps1 .iso .img .lnk .hta .jar`

### Date / Time

| Query | Matches |
|-------|---------|
| `Received:2026-06-11` | emails received on that date |
| `Received>=2026-06-01` | on or after date |
| `Received<=2026-06-11` | on or before date |
| `Received:2026-06-01..2026-06-11` | date range |
| `Sent:2026-06-11` | by sent date |

### Message body / content

| Query | Matches |
|-------|---------|
| `Body:"click here to verify"` | phrase in body |
| `"reset your password"` | phrase anywhere in message |
| `http://evil.com` | URL in body |

### Size

| Query | Matches |
|-------|---------|
| `Size>5000000` | larger than 5 MB (bytes) |
| `Size:1000000..5000000` | between 1–5 MB |

---

## Combining conditions

```
# Sender + subject
From:"noreply@paypal-secure.com" AND Subject:"urgent"

# Domain + attachment
From:*@evil-domain.com AND HasAttachment:true

# Subject + date range
Subject:"invoice" AND Received:2026-06-01..2026-06-11

# Attachment extension + date
AttachmentExtension:.exe AND Received>=2026-06-01

# Exclude known safe sender
From:*@suspicious.com AND NOT From:"legit@suspicious.com"

# Multiple subjects (OR)
Subject:"verify account" OR Subject:"suspended" OR Subject:"unusual activity"
```

---

## IR Playbook templates

### Credential phishing
```
From:*@phish-domain.com AND Subject:"verify"
Subject:"account suspended" OR Subject:"unusual sign-in" OR Subject:"verify your identity"
Body:"click here" AND HasAttachment:false
```

### Malicious attachment campaign
```
AttachmentExtension:.exe AND Received:2026-06-11
AttachmentExtension:.zip AND From:*@unknown-sender.com
Attachment:"invoice*" AND AttachmentExtension:.zip
HasAttachment:true AND From:*@newly-registered-domain.com
```

### BEC (Business Email Compromise)
```
Subject:"wire transfer" OR Subject:"urgent payment" OR Subject:"change bank details"
From:"ceo-name*" AND NOT From:*@yourdomain.com
Subject:"invoice" AND From:*@gmail.com
```

### Spear phishing by URL
```
Body:"http://fake-login*"
Body:"sharepoint-verify*"
Body:"docusign*" AND NOT From:*@docusign.com
```

### Date-scoped sweep (after IOC received)
```
From:*@ioc-domain.com AND Received:2026-06-01..2026-06-11
Attachment:"malware_name*" AND Received>=2026-06-10
```

---

## Usage in script

When the script prompts **[5] Custom KQL** you can paste any query from above directly:

```
Select: 5
KQL query: From:*@paypal-secure-verify.com AND AttachmentExtension:.zip
```

```
Select: 5
KQL query: Subject:"URGENT" AND HasAttachment:true AND Received>=2026-06-11
```

---

## Limitations

| Limitation | Detail |
|-----------|--------|
| Max results | 10 000 per mailbox (use `New-MailboxSearch` for more) |
| Wildcard position | Only trailing wildcard: `phish*` OK, `*phish` NOT supported |
| Regex | Not supported in KQL |
| Attachment content | KQL searches attachment text if indexed; binary files not indexed |
| Deleted items | `Search-Mailbox` searches Deleted Items folder by default |

---

## References

- [Exchange KQL reference](https://learn.microsoft.com/en-us/exchange/policy-and-compliance/ediscovery/message-properties-and-search-operators)
- [Search-Mailbox cmdlet](https://learn.microsoft.com/en-us/powershell/module/exchange/search-mailbox)
- [MITRE T1566 — Phishing](https://attack.mitre.org/techniques/T1566/)
