@{
    # Settings for Tools/Docs/Build-ReferenceDocs.ps1. Paths are relative to this file. Another
    # repository can reuse the generator by copying Tools/Docs and writing its own copy of this file.
    ScriptRoot   = 'Scripts'
    ModuleRoot   = 'Modules'
    PublicDir    = 'Public'
    DocsDir      = 'docs'
    ReferenceDir = 'reference'
    NavFile      = 'zensical.toml'
    # Public base URL of the published site (the docs workflow derives the same value for site_url).
    # Each documented command's first .LINK must be its page URL under it, for Get-Help -Online.
    SiteUrl      = 'https://jesse-slaton.github.io/powershell-utilities/'
    SourceUrl    = 'https://github.com/jesse-slaton/powershell-utilities/blob/main/'
}
