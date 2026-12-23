# AgentContract

<!-- Generated from the comment-based help in Modules/AgentContract/AgentContract.psd1. Edit the help there, not this page. -->

The shared contract for scripts that an AI agent may run: one JSON document on stdout, one JSON error line on stderr, fixed exit codes, a machine-set allowed root, an item cap, and a dry run whose plan token the apply run must pass back.

Manifest: [`Modules/AgentContract/AgentContract.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/AgentContract/AgentContract.psd1). Version 0.1.0, PowerShell 7.4 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Exit-AgentContract](Exit-AgentContract.md) | Stops an agent-callable script with one of the contract's failure kinds. |
| [Invoke-AgentContract](Invoke-AgentContract.md) | Runs an agent-callable script: checks its input, plans, and applies a plan only with its token. |
