# BaselineAudit

<!-- Generated from the comment-based help in Modules/BaselineAudit/BaselineAudit.psd1. Edit the help there, not this page. -->

Reads, summarises and renders the shared baseline audit result that the HardeningKitty and PowerSTIG audit scripts write.

Manifest: [`Modules/BaselineAudit/BaselineAudit.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/BaselineAudit/BaselineAudit.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Export-BaselineAuditHtml](Export-BaselineAuditHtml.md) | Writes a self-contained HTML report for one shared baseline audit result file. |
| [Get-BaselineAuditSummary](Get-BaselineAuditSummary.md) | Summarises one shared baseline audit result file: counts by result and severity, the failed settings and the settings that were not read. |
| [Read-BaselineAuditResult](Read-BaselineAuditResult.md) | Reads one shared baseline audit result JSON file and validates it against schema version 1. |
