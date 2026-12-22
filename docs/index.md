# powershell-utilities

A collection of PowerShell scripts and modules for system administration and endpoint
management.

- New here? Start with [Getting started](guides/getting-started.md).
- The [reference](reference/index.md) has one page per script and per exported module command,
  generated from the comment-based help.
- The [guides](guides/index.md) cover baseline audits and how to contribute code.
- Most scripts run on this computer, and many also run on other computers over WinRM or SSH. The
  [RemoteTarget](reference/modules/RemoteTarget/index.md) module supplies the shared
  `-ComputerName`, `-HostName` and `-Session` parameters.

```mermaid
flowchart LR
  src[Scripts and Modules] --> gen[Reference generator]
  guides[Hand-written guides] --> site[Strict site build]
  gen --> site
  site --> pages[GitHub Pages]
```
