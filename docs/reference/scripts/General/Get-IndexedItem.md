# Get-IndexedItem

<!-- Generated from the comment-based help in Scripts/General/Get-IndexedItem.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Get-IndexedItem`.

Script: [`Scripts/General/Get-IndexedItem.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-IndexedItem.ps1)

## Function Get-IndexedItem

Gets files which have been indexed by Windows desktop search

### Description (Get-IndexedItem)

Searches the Windows index on the local computer or a remote file serving computer Looking for file properties or free text searching over contents

### Syntax (Get-IndexedItem)

```powershell
Get-IndexedItem [[-Filter] <String[]>] [[-path] <String>] [[-orderby] <String[]>] [[-First] <int>] [[-Value] <String>] [[-Property] <String[]>] [-recurse] [-list] [-NoFiles] [<CommonParameters>]
```

### Parameters (Get-IndexedItem)

#### -Filter (Get-IndexedItem)

Alias WHERE, INCLUDE A single string containing a WHERE condition, or multiple conditions linked with AND or Multiple strings each with a single Condition, which will be joined together. The function tries to add Prefixes and single quotes if they are omitted If no \=, &gt;,&lt; , Like or Contains is specified the terms will be used in a freeText contains search Syntax Information for CONTAINS and FREETEXT can be found at <http://msdn.microsoft.com/en-us/library/dd626247(v=office.11).aspx>

- Type: `String[]`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No
- Aliases: `Where`, `Include`

#### -path (Get-IndexedItem)

A single string containing a path which should be searched. This may be a UNC path to a share on a remote computer

- Type: `String`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

#### -orderby (Get-IndexedItem)

Alias SORT Either a single string containing one or more Order BY conditions, or multiple string each with a single condition which will be joined together

- Type: `String[]`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No
- Aliases: `Sort`

#### -First (Get-IndexedItem)

Alias TOP A single integer representing the number of items to be returned.

- Type: `int`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No
- Aliases: `Top`

#### -Value (Get-IndexedItem)

Alias GROUP A single string containing a Field name. If specified the search will return the Values in this field, instead of objects for the items found by the query terms.

- Type: `String`
- Mandatory: No
- Position: 4
- Default value: None
- Pipeline input: No
- Aliases: `Group`

#### -Property (Get-IndexedItem)

Alias SELECT One or more field names to return instead of the full default field list. Short names get their System.\* prefix added, as in -Filter.

- Type: `String[]`
- Mandatory: No
- Position: 5
- Default value: None
- Pipeline input: No
- Aliases: `Select`

#### -recurse (Get-IndexedItem)

If Path is specified only a single folder is searched Unless -Recurse is specified If path is not specified the whole index is searched, and recurse is ignored.

- Type: `Switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

#### -list (Get-IndexedItem)

Instead of querying the index produces a list of known field names, with short names and aliases which may be used instead.

- Type: `Switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

#### -NoFiles (Get-IndexedItem)

Normally if files are found the command returns a file object with additional properties, which can be piped into commands which accept files. This switch prevents the file being fetched improving performance when the file object is not needed.

- Type: `Switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### Examples (Get-IndexedItem)

#### Example 1 (Get-IndexedItem)

```powershell
Get-IndexedItem -Filter "Contains(*,'Stingray')", "kind = 'picture'", "keywords='portfolio'"
```

Finds picture files anywhere on the local machine, which have 'Portfolio' as a keyword tag, and 'stringray' in any indexed property.

#### Example 2 (Get-IndexedItem)

```powershell
Get-IndexedItem Stingray, kind=picture, keyword=portfolio | copy -destination e:\
```

Finds the same pictures as the previous example but uses Keyword as a alias for KeywordS, and leaves the ' marks round Portfolio and Contains() round stingray to be automatically inserted Copies the found files to drive E:

#### Example 3 (Get-IndexedItem)

```powershell
Get-IndexedItem -filter stingray -path OneIndex14:// -recurse
```

Finds OneNote items containing "Stingray" (note, nothing will be found without -recurse)

#### Example 4 (Get-IndexedItem)

```powershell
start (Get-IndexedItem -filter stingray -path OneIndex14:// -recurse -first 1 -orderby rank)
```

Finds the highest ranked one not page for stingray and opens it. Note Start-process (canonical name for Start) does not support piped input.

#### Example 5 (Get-IndexedItem)

```powershell
Get-IndexedItem -filter stingray -path ([system.environment]::GetFolderPath( [system.environment+specialFolder]::MyPictures )) -recurse
```

Looks for pictures with stingray in any indexed property, limiting the scope of the search to the current users 'My Pictures' folder and its subfolders.

#### Example 6 (Get-IndexedItem)

```powershell
Get-IndexedItem -Filter "system.kind = 'recordedTV' " -order "System.RecordedTV.RecordingTime" -path "\\atom-engine\users" -recurse | format-list path,title,episodeName,programDescription
```

Finds recorded TV files on a remote server named 'Atom-Engine' which are accessible via a share named 'users'. Field name prefixes are specified explicitly instead of letting the function add them Results are displayed as a list using a subset of the available fields specific to recorded TV

#### Example 7 (Get-IndexedItem)

```powershell
Get-IndexedItem -Value "kind" -path \\atom-engine\users  -recurse
```

Lists the kinds of files available on the on the 'users' share of a remote server named 'Atom-Engine'

#### Example 8 (Get-IndexedItem)

```powershell
Get-IndexedItem -Value "title" -filter "kind=recordedtv" -path \\atom-engine\users  -recurse
```

Lists the titles of RecordedTv files available on the on the 'users' share of a remote server named 'Atom-Engine'

#### Example 9 (Get-IndexedItem)

```powershell
Start (Get-IndexedItem -path "\\atom-engine\users" -recurse -Filter "title= 'Formula 1' " -order "System.RecordedTV.RecordingTime DESC" -top 1 )
```

Finds files entitled "Formula 1" on the 'users' share of a remote server named 'Atom-Engine' Selects the most recent one by TV recording date, and opens it on the local computer. Note: start does not support piped input.

#### Example 10 (Get-IndexedItem)

```powershell
Get-IndexedItem -Filter "System.Kind = 'Music' AND AlbumArtist like '%'  " | Group-Object -NoElement -Property "AlbumArtist" | sort -Descending -property count
```

Gets all music files with an Album Artist set, using a single combined where condition and a mixture of implicit and explicit field prefixes. The result is grouped by Artist and sorted to give popular artist first

#### Example 11 (Get-IndexedItem)

```powershell
Get-IndexedItem "itemtype='.mp3'","AlbumArtist like '%'","RatingText <> '1 star'" -NoFiles -orderby encodingBitrate,size | ft -a AlbumArtist,
Title, @{n="size"; e={($_.size/1MB).tostring("n2")+"MB" }},@{n="duration";e={$_.duration.totalseconds.tostring("n0")+"sec"}},
@{n="Byes/Sec";e={($_.size/128/$_.duration.totalSeconds).tostring("n0")+"Kb/s"}},@{n="Encoding";e={($_.EncodingBitrate/1000).tostring("n0")+"Kb/s"}},
@{n="Sample Rate";e={($_.sampleRate/1000).tostring("n1")+"KHz"}}
```

Shows MP3 files with Artist and Track name, showing Size, duration, actual and encoding bits per second and sample rate

#### Example 12 (Get-IndexedItem)

```powershell
Get-IndexedItem -path c:\ -recurse  -Filter cameramaker=pentax* -Property focallength | group focallength -no | sort -property @{e={[double]$_.name}}
```

Gets all the items which have a the camera maker set to pentax, anywhere on the C: driv but ONLY get their focallength property, and return a sorted count of how many of each focal length there are.

### Notes (Get-IndexedItem)

Requires Windows with the Windows Search service running; the query goes through its OLE DB provider (Search.CollatorDSO). Searching a remote computer needs a UNC path to a share on a computer whose Windows Search service indexes that share. Read-only: the function queries the index and, unless -NoFiles is given, reads the found file objects. The script only defines Get-IndexedItem; dot-source it to use the function.

\$t\=(Get-IndexedItem -Value "title" -filter "kind\=recordedtv" -path \\\\atom-engine\\users  -recurse \| Select-List -Property title).title start (Get-IndexedItem -filter "kind\=recordedtv","title\='\$t'" -path \\\\atom-engine\\users  -recurse \| Select-List -Property ORIGINALBROADCASTDATE,PROGRAMDESCRIPTION)
