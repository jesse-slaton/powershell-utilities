# powershell-utilities

A collection of PowerShell scripts and modules for system administration and endpoint
management. This site is being built up in stages. The [reference](reference/index.md) is
generated from the comment-based help of every script and module; the guides arrive in later
releases, and the [README](https://github.com/jesse-slaton/powershell-utilities#readme) remains
the full entry point until then.

```mermaid
flowchart LR
  src[Scripts and Modules] --> gen[Reference generator]
  guides[Hand-written guides] --> site[Strict site build]
  gen --> site
  site --> pages[GitHub Pages]
```
