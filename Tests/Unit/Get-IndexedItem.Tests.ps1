Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # Builds a DataTable the way the Windows Search OLE DB provider shapes its result: one
    # column per property, named with its full System.* name, and DBNull for an unset value.
    function New-IndexTable {
        param ([hashtable[]]$Row)
        $table = [System.Data.DataTable]::new()
        $columns = @($Row | ForEach-Object { $_.Keys } | Select-Object -Unique)
        foreach ($column in $columns) { $null = $table.Columns.Add($column, [object]) }
        foreach ($values in $Row) {
            $newRow = $table.NewRow()
            foreach ($column in $columns) {
                $newRow[$column] = if ($values.ContainsKey($column)) { $values[$column] } else { [System.DBNull]::Value }
            }
            $table.Rows.Add($newRow)
        }
        , $table
    }
}

Describe 'Get-IndexedItem' {
    BeforeEach {
        $script:Sql = $null
        $script:ConnectionString = $null
        $script:IndexTable = $null

        # The OLE DB data adapter exists only on Windows, so it is mocked: the mock records the
        # SQL and the connection string the function builds, and Fill hands back the test's
        # table. Any other New-Object call (the DataSet, the output objects) is the real one.
        Mock New-Object {
            $script:Sql = $ArgumentList[0]
            $script:ConnectionString = $ArgumentList[1]
            $adapter = [pscustomobject]@{ Table = $script:IndexTable }
            $adapter | Add-Member -MemberType ScriptMethod -Name Fill -Value {
                param ($DataSet)
                if (-not $this.Table) { return 0 }
                $DataSet.Tables.Add($this.Table)
                $this.Table.Rows.Count
            }
            $adapter
        } -ParameterFilter { $TypeName -eq 'system.data.oledb.oleDBDataadapter' }
        Mock Resolve-Path { [pscustomobject]@{ ProviderPath = 'C:\Users\x' } }
        Mock Get-Item { [pscustomobject]@{ FullName = $LiteralPath } }
    }

    Context 'the field list (-List)' {
        BeforeEach {
            $script:Fields = @(Get-IndexedItem -List)
        }

        It 'lists the known fields with their full and short names, without querying the index' {
            $title = @($script:Fields | Where-Object { $_.FullName -eq 'System.Title' })
            $title.Count | Should -Be 1
            $title[0].ShortName | Should -Be 'Title'
            Should -Invoke New-Object -Times 0 -Exactly -ParameterFilter { $TypeName -eq 'system.data.oledb.oleDBDataadapter' }
        }

        It 'lists fields of every prefix group' {
            foreach ($fullName in 'System.Photo.FocalLength', 'System.Image.VerticalSize', 'System.Music.Genre', 'System.Audio.SampleRate', 'System.Media.Duration', 'System.RecordedTV.StationName', 'System.Search.Rank') {
                # An aliased field (Height, Name, ...) is listed again under its alias.
                @($script:Fields | Where-Object { $_.FullName -eq $fullName }).Count | Should -BeGreaterOrEqual 1
            }
        }

        It 'lists the aliases as short names of the field they stand for' {
            $width = @($script:Fields | Where-Object { $_.ShortName -eq 'Width' })
            $width.Count | Should -Be 1
            $width[0].FullName | Should -Be 'System.Image.HorizontalSize'
            @($script:Fields | Where-Object { $_.ShortName -eq 'Tag' })[0].FullName | Should -Be 'System.Keywords'
        }
    }

    Context 'the query it builds' {
        It 'connects to the Windows Search provider' {
            $null = Get-IndexedItem -Filter 'kind=picture'
            $script:ConnectionString | Should -Be "Provider=Search.CollatorDSO;Extended Properties='Application=Windows';"
        }

        It 'selects every known field from SYSTEMINDEX, each with its System.* prefix' {
            $null = Get-IndexedItem -Filter 'kind=picture'
            $script:Sql | Should -Match '^SELECT System\.ItemName, System\.ItemUrl, '
            $script:Sql | Should -Match 'System\.Photo\.fNumber, '
            $script:Sql | Should -Match 'System\.Audio\.SampleSize FROM SYSTEMINDEX WHERE '
        }

        It 'warns and returns without querying when there is neither a path nor a filter' {
            # The warning is the thing under test; -WarningVariable captures it, so keep it off the console.
            $result = Get-IndexedItem -WarningVariable warned -WarningAction SilentlyContinue
            $result | Should -BeNullOrEmpty
            "$warned" | Should -Be 'You need to specify either a path , or a filter.'
            Should -Invoke New-Object -Times 0 -Exactly -ParameterFilter { $TypeName -eq 'system.data.oledb.oleDBDataadapter' }
        }

        It 'adds the System. prefix and quotes to a filter such as kind=picture' {
            $null = Get-IndexedItem -Filter 'kind=picture'
            $script:Sql | Should -BeLike "* WHERE System.kind = 'picture' "
        }

        It 'turns a term with no operator into a Contains search over every field' {
            $null = Get-IndexedItem -Filter 'stingray'
            $script:Sql | Should -BeLike "* WHERE Contains(*,'stingray')"
        }

        It 'joins several filters with AND' {
            $null = Get-IndexedItem -Filter 'kind=picture', 'stingray'
            $script:Sql | Should -BeLike "* WHERE System.kind = 'picture'  AND Contains(*,'stingray')"
        }

        It 'accepts the filter positionally and by its Where alias' {
            $null = Get-IndexedItem 'stingray'
            $script:Sql | Should -BeLike "* WHERE Contains(*,'stingray')"
            $null = Get-IndexedItem -Where 'otter'
            $script:Sql | Should -BeLike "* WHERE Contains(*,'otter')"
        }

        It 'turns a trailing wildcard into % and = into LIKE' {
            $null = Get-IndexedItem -Filter 'title=a*'
            $script:Sql | Should -BeLike "* WHERE System.title LIKE 'a%' "
        }

        It 'replaces an alias field name with the field it stands for' {
            $null = Get-IndexedItem -Filter 'CreationTime > 5'
            $script:Sql | Should -BeLike '* WHERE System.DateCreated > 5'
        }

        It 'leaves an explicit field prefix as typed' {
            $null = Get-IndexedItem -Filter "System.Kind = 'Music' AND AlbumArtist like '%'"
            $script:Sql | Should -BeLike "* WHERE System.Kind LIKE 'Music' AND System.Music.AlbumArtist like '%'"
        }

        It 'limits the rows with -First (alias Top)' {
            $null = Get-IndexedItem -Filter 'stingray' -Top 5
            $script:Sql | Should -Match '^SELECT TOP 5 System\.ItemName'
        }

        It 'selects only the -Property fields, expanding aliases and prefixes' {
            $null = Get-IndexedItem -Filter 'stingray' -Property Name, Title
            $script:Sql | Should -Match '^SELECT System\.FileName, System\.Title FROM SYSTEMINDEX WHERE '
        }

        It 'orders by the -OrderBy fields and joins several with a comma' {
            $null = Get-IndexedItem -Filter 'stingray' -OrderBy 'rank', 'size'
            $script:Sql | Should -BeLike '* ORDER BY System.Search.rank , System.size'
        }

        It 'groups the values of one field with -Value' {
            $null = Get-IndexedItem -Value 'kind' -Filter 'title=x'
            $script:Sql | Should -BeLike 'GROUP ON System.kind OVER ( SELECT System.kind FROM SYSTEMINDEX WHERE *'
            $script:Sql | Should -BeLike "* System.kind Like '%' )"
        }
    }

    Context 'the path' {
        It 'searches one folder (DIRECTORY) for a local path with no scheme, resolving it first' {
            $null = Get-IndexedItem -Path 'C:\Users\x'
            Should -Invoke Resolve-Path -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Users\x' }
            $script:Sql | Should -BeLike "* WHERE  DIRECTORY = 'file:C:/Users/x' "
        }

        It 'searches the folder and its subfolders (SCOPE) with -Recurse' {
            $null = Get-IndexedItem -Path 'C:\Users\x' -Recurse
            $script:Sql | Should -BeLike "* WHERE  SCOPE = 'file:C:/Users/x' "
        }

        It 'adds the path to the filter with AND' {
            $null = Get-IndexedItem -Filter 'stingray' -Path 'C:\Users\x' -Recurse
            $script:Sql | Should -BeLike "* WHERE Contains(*,'stingray') AND  SCOPE = 'file:C:/Users/x' "
        }

        It 'keeps a path that already has a scheme and does not resolve it' {
            $null = Get-IndexedItem -Filter 'stingray' -Path 'OneIndex14://' -Recurse
            Should -Invoke Resolve-Path -Times 0 -Exactly
            $script:Sql | Should -BeLike "* SCOPE = 'OneIndex14://' "
        }

        It 'queries the remote computer named in a UNC path' {
            $null = Get-IndexedItem -Path '\\srv\users' -Recurse
            $script:Sql | Should -Match ' FROM srv\.SYSTEMINDEX WHERE '
        }

        It 'does not turn a local path with no scheme into a command named =' {
            { Get-IndexedItem -Path 'C:\Users\x' } | Should -Not -Throw
        }

        It 'throws the resolve error for a local path that does not exist' {
            Mock Resolve-Path { throw 'Cannot find path' }
            { Get-IndexedItem -Path 'C:\Nope' } | Should -Throw 'Cannot find path'
        }
    }

    Context 'the results' {
        It 'returns nothing when the index finds nothing' {
            $script:IndexTable = $null
            Get-IndexedItem -Filter 'stingray' | Should -BeNullOrEmpty
        }

        It 'returns the found file with the row''s properties added, prefix removed, and skips nulls' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.ItemUrl' = 'file:C:/pics/a.jpg'; 'System.Title' = 'Otter'; 'System.Comment' = [System.DBNull]::Value }
            $found = @(Get-IndexedItem -Filter 'otter')
            $found.Count | Should -Be 1
            Should -Invoke Get-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\pics\a.jpg' -and $Force }
            $found[0].Title | Should -Be 'Otter'
            $found[0].PSObject.Properties.Name | Should -Not -Contain 'Comment'
        }

        It 'returns a Path object with a ToString that gives the path when -NoFiles is set' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.ItemUrl' = 'file:C:/pics/a.jpg'; 'System.Title' = 'Otter' }
            $found = @(Get-IndexedItem -Filter 'otter' -NoFiles)
            Should -Invoke Get-Item -Times 0 -Exactly
            $found[0].Path | Should -Be 'file:C:/pics/a.jpg'
            $found[0].ToString() | Should -Be 'file:C:/pics/a.jpg'
            $found[0].Title | Should -Be 'Otter'
        }

        It 'returns a property-only object for a row with no item URL' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.Title' = 'Otter' }
            $found = @(Get-IndexedItem -Filter 'otter')
            $found.Count | Should -Be 1
            Should -Invoke Get-Item -Times 0 -Exactly
            $found[0].Title | Should -Be 'Otter'
        }

        It 'returns an object per row' {
            $script:IndexTable = New-IndexTable -Row @(@{ 'System.ItemUrl' = 'x:1'; 'System.Title' = 'one' }, @{ 'System.ItemUrl' = 'x:2'; 'System.Title' = 'two' })
            $found = @(Get-IndexedItem -Filter 'x' -NoFiles)
            ($found.Title) | Should -Be @('one', 'two')
        }

        It 'adds an alias property for each aliased field the row has' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.ItemUrl' = 'x:1'; 'System.FileName' = 'a.jpg'; 'System.Size' = 42 }
            $found = @(Get-IndexedItem -Filter 'x' -NoFiles)
            $found[0].Name | Should -Be 'a.jpg'
            $found[0].Length | Should -Be 42
        }

        It 'returns the duration as a timespan instead of 100-nanosecond ticks' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.ItemUrl' = 'x:1'; 'System.Media.Duration' = [decimal]30000000000 }
            $found = @(Get-IndexedItem -Filter 'x' -NoFiles)
            $found[0].Duration | Should -BeOfType [timespan]
            $found[0].Duration.TotalSeconds | Should -Be 3000
        }

        It 'returns only the values of the grouped field with -Value' {
            $script:IndexTable = New-IndexTable -Row @(@{ 'System.Kind' = 'picture' }, @{ 'System.Kind' = 'music' })
            $found = @(Get-IndexedItem -Value 'kind' -Filter 'x=y')
            ($found.kind) | Should -Be @('picture', 'music')
            Should -Invoke Get-Item -Times 0 -Exactly
        }

        It 'returns a property-only object under strict mode when the row has no item URL or alias columns' {
            $script:IndexTable = New-IndexTable -Row @{ 'System.Title' = 'Otter' }
            $found = @(& { Set-StrictMode -Version 3.0; Get-IndexedItem -Filter 'otter' })
            $found.Count | Should -Be 1
            $found[0].Title | Should -Be 'Otter'
            Should -Invoke Get-Item -Times 0 -Exactly
        }

        It 'returns the found file, aliases and duration under strict mode' {
            $script:IndexTable = New-IndexTable -Row @{
                'System.ItemUrl'       = 'file:C:/pics/a.jpg'
                'System.FileName'      = 'a.jpg'
                'System.Title'         = 'Otter'
                'System.Media.Duration' = [decimal]30000000000
            }
            $found = @(& { Set-StrictMode -Version 3.0; Get-IndexedItem -Filter 'otter' })
            $found.Count | Should -Be 1
            $found[0].Name | Should -Be 'a.jpg'
            $found[0].Title | Should -Be 'Otter'
            $found[0].Duration | Should -BeOfType [timespan]
            $found[0].Duration.TotalSeconds | Should -Be 3000
        }
    }
    It 'sets strict mode inside Get-IndexedItem' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-IndexedItem' }, $true)
        $statements = @()
        foreach ($block in @($function.Body.BeginBlock, $function.Body.ProcessBlock, $function.Body.EndBlock)) {
            if ($block) { $statements += @($block.Statements) }
        }
        @($statements | Where-Object { $_.Extent.Text -match '^Set-StrictMode -Version 3\.0' }).Count | Should -Be 1
    }
}
