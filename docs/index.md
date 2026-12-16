# powershell-utilities

This one-page site is the documentation spike for issue 286. It checks three things: the
strict build, a Mermaid diagram, and search. To test search, look for the word heliotrope,
which appears only on this page.

```mermaid
flowchart LR
  src[Scripts and Modules] --> gen[Reference generator]
  guides[Hand-written guides] --> site[Strict site build]
  gen --> site
  site --> pages[GitHub Pages]
```
