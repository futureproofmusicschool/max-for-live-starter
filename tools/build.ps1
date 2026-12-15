# Build and check Max for Live devices on Windows. Same job and same rules as
# tools/build.py, written for Windows PowerShell 5.1 with nothing extra
# installed. tests/ holds the shared cases both tools must pass.
#
# Each device has one source file, devices/<Name>.json. That file IS the Max
# patcher. This script checks it, then writes devices/<Name>.amxd: a 32 byte
# header, the source text, and a newline plus a zero byte. It writes the exact
# same bytes as build.py.
#
# Use (from the project folder; works the same in PowerShell, cmd and Git Bash):
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/build.ps1
#       check and build every device
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools/build.ps1 "devices/Name.json"
#       check and build one device
#   ... tools/build.ps1 check            check every device and its .amxd
#   ... tools/build.ps1 verify "x.amxd"  check a finished .amxd file
#   ... tools/build.ps1 test             run the self tests

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- strict JSON
# Our own parser, so numbers, true/false and repeated names are handled exactly
# like build.py: whole numbers become [long], other numbers [double], objects a
# case-sensitive Dictionary, lists an [object[]].

class StrictJson {
    static [regex]$NumRx = [regex]::new('\G-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?')
    [string]$S
    [int]$I
    [int]$Depth

    StrictJson([string]$Text) {
        $this.S = $Text
        $this.I = 0
        $this.Depth = 0
    }

    [void] Fail([string]$Why) {
        throw ('character ' + $this.I + ': ' + $Why)
    }

    [void] Ws() {
        while ($this.I -lt $this.S.Length) {
            $c = $this.S[$this.I]
            if ($c -ceq ' ' -or $c -ceq "`t" -or $c -ceq "`n" -or $c -ceq "`r") { $this.I++ } else { break }
        }
    }

    [object] Document() {
        $this.Ws()
        $v = $this.Value()
        $this.Ws()
        if ($this.I -ne $this.S.Length) { $this.Fail('extra text after the end') }
        return $v
    }

    [object] Value() {
        if ($this.I -ge $this.S.Length) { $this.Fail('the file ends too early') }
        $c = $this.S[$this.I]
        if ($c -ceq '{') { return $this.Obj() }
        if ($c -ceq '[') { return $this.Arr() }
        if ($c -ceq '"') { return $this.Str() }
        if ($this.Word('true')) { return $true }
        if ($this.Word('false')) { return $false }
        if ($this.Word('null')) { return $null }
        return $this.Num()
    }

    [bool] Word([string]$W) {
        if ($this.I + $W.Length -le $this.S.Length -and $this.S.Substring($this.I, $W.Length) -ceq $W) {
            $this.I += $W.Length
            return $true
        }
        return $false
    }

    [void] Enter() {
        $this.Depth++
        if ($this.Depth -gt 64) { $this.Fail('the file is nested too deeply') }
    }

    [object] Obj() {
        $this.Enter()
        $d = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
        $this.I++
        $this.Ws()
        if ($this.I -lt $this.S.Length -and $this.S[$this.I] -ceq '}') {
            $this.I++
            $this.Depth--
            return $d
        }
        while ($true) {
            $this.Ws()
            if ($this.I -ge $this.S.Length -or $this.S[$this.I] -cne '"') { $this.Fail('expected a name in double quotes') }
            $k = $this.Str()
            $this.Ws()
            if ($this.I -ge $this.S.Length -or $this.S[$this.I] -cne ':') { $this.Fail('expected a colon') }
            $this.I++
            $this.Ws()
            $v = $this.Value()
            if ($d.ContainsKey($k)) { $this.Fail('the name "' + $k + '" appears twice in one {...}') }
            $d[$k] = $v
            $this.Ws()
            if ($this.I -ge $this.S.Length) { $this.Fail('the file ends too early') }
            $c = $this.S[$this.I]
            $this.I++
            if ($c -ceq '}') { break }
            if ($c -cne ',') { $this.Fail('expected a comma or }') }
        }
        $this.Depth--
        return $d
    }

    [object] Arr() {
        $this.Enter()
        $list = New-Object 'System.Collections.Generic.List[object]'
        $this.I++
        $this.Ws()
        if ($this.I -lt $this.S.Length -and $this.S[$this.I] -ceq ']') {
            $this.I++
            $this.Depth--
            return $list.ToArray()
        }
        while ($true) {
            $this.Ws()
            $list.Add($this.Value())
            $this.Ws()
            if ($this.I -ge $this.S.Length) { $this.Fail('the file ends too early') }
            $c = $this.S[$this.I]
            $this.I++
            if ($c -ceq ']') { break }
            if ($c -cne ',') { $this.Fail('expected a comma or ]') }
        }
        $this.Depth--
        return $list.ToArray()
    }

    [string] Str() {
        $sb = New-Object System.Text.StringBuilder
        $this.I++
        while ($true) {
            if ($this.I -ge $this.S.Length) { $this.Fail('a text in quotes never ends') }
            $c = $this.S[$this.I]
            $this.I++
            if ($c -ceq '"') { break }
            if ([int]$c -lt 32) { $this.Fail('a control character inside quotes') }
            if ($c -ceq '\') {
                if ($this.I -ge $this.S.Length) { $this.Fail('a text in quotes never ends') }
                $e = $this.S[$this.I]
                $this.I++
                if ($e -ceq '"') { [void]$sb.Append('"') }
                elseif ($e -ceq '\') { [void]$sb.Append('\') }
                elseif ($e -ceq '/') { [void]$sb.Append('/') }
                elseif ($e -ceq 'b') { [void]$sb.Append([char]8) }
                elseif ($e -ceq 'f') { [void]$sb.Append([char]12) }
                elseif ($e -ceq 'n') { [void]$sb.Append([char]10) }
                elseif ($e -ceq 'r') { [void]$sb.Append([char]13) }
                elseif ($e -ceq 't') { [void]$sb.Append([char]9) }
                elseif ($e -ceq 'u') {
                    if ($this.I + 4 -gt $this.S.Length) { $this.Fail('a short \u escape') }
                    $hex = $this.S.Substring($this.I, 4)
                    if ($hex -cnotmatch '^[0-9a-fA-F]{4}$') { $this.Fail('a bad \u escape') }
                    [void]$sb.Append([char][Convert]::ToInt32($hex, 16))
                    $this.I += 4
                }
                else { $this.Fail('an unknown \ escape') }
            } else {
                [void]$sb.Append($c)
            }
        }
        return $sb.ToString()
    }

    [object] Num() {
        $m = [StrictJson]::NumRx.Match($this.S, $this.I)
        if (-not $m.Success -or $m.Length -eq 0) { $this.Fail('expected a value') }
        $text = $m.Value
        $this.I += $text.Length
        $inv = [Globalization.CultureInfo]::InvariantCulture
        if ($m.Groups[2].Success -or $m.Groups[3].Success) {
            $d = 0.0
            if (-not [double]::TryParse($text, [Globalization.NumberStyles]::Float, $inv, [ref]$d) -or [double]::IsInfinity($d) -or [double]::IsNaN($d)) {
                $this.Fail('the number ' + $text + ' is too large')
            }
            return $d
        }
        if ($text.TrimStart('-').Length -gt 15) { $this.Fail('the number ' + $text + ' is too large') }
        return [long]::Parse($text, $inv)
    }
}

function Read-Json([string]$Text) {
    $p = [StrictJson]::new($Text)
    return ,($p.Document())
}

$Root = Split-Path -Parent $PSScriptRoot
$Devices = Join-Path $Root 'devices'
$Table = Read-Json ([IO.File]::ReadAllText((Join-Path $Root 'tools/objects.json')))
$BoxTable = $Table['boxes']
$ObjTable = $Table['objects']
$TypeTable = $Table['types']
$DeviceHeight = [double]$Table['device_height']
$MaxWidth = [double]$Table['max_device_width']
$MaxShort = [int]$Table['max_short_name']
$MaxPorts = 64
$NumberWord = '^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$'

# ---------------------------------------------------------------- types

function Is-Obj($V) { return ($null -ne $V) -and ($V -is [System.Collections.Generic.Dictionary[string,object]]) }
function Is-List($V) { return ($null -ne $V) -and ($V -is [object[]]) }
function Is-Int($V) { return ($null -ne $V) -and ($V -is [long]) }
function Is-Num($V) { return ($null -ne $V) -and (($V -is [long]) -or ($V -is [double])) }
function Is-Str($V) { return ($null -ne $V) -and ($V -is [string]) }
function Is-One($V) { return (Is-Int $V) -and ($V -eq 1) }

function Get-Prop($Obj, [string]$Name) {
    if (-not (Is-Obj $Obj)) { return $null }
    if (-not $Obj.ContainsKey($Name)) { return $null }
    return ,($Obj[$Name])
}

function To-Number([string]$Word) {
    if ($Word -cnotmatch $NumberWord) { return $null }
    $d = 0.0
    if (-not [double]::TryParse($Word, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $null }
    if ([double]::IsInfinity($d) -or [double]::IsNaN($d)) { return $null }
    return $d
}

function To-Count([string]$Word) {
    if ($Word -cnotmatch $NumberWord) { return $null }
    $d = To-Number $Word
    if ($null -eq $d) { return -1 }
    if ([math]::Abs($d) -gt 1000000) { return -1 }
    return [int][math]::Truncate($d)
}

function Add-Problem($P, [string]$Code, [string]$Msg) {
    [void]$P.Add((New-Object PSObject -Property @{ Code = $Code; Msg = $Msg }))
}

function New-Problems {
    return ,(New-Object System.Collections.ArrayList)
}

function New-List {
    return ,(New-Object System.Collections.ArrayList)
}

# ---------------------------------------------------------------- bytes

function Normalize-Source([byte[]]$Raw) {
    $start = 0
    if ($Raw.Length -ge 3 -and $Raw[0] -eq 0xEF -and $Raw[1] -eq 0xBB -and $Raw[2] -eq 0xBF) { $start = 3 }
    $out = New-Object System.Collections.Generic.List[byte]
    $line = 1
    for ($i = $start; $i -lt $Raw.Length; $i++) {
        $b = $Raw[$i]
        if ($b -gt 127) {
            return @{ Text = $null; Code = 'E_ASCII'; Msg = ('line ' + $line + ' has a character that is not plain ASCII. Use plain letters, or write it as \u00e9 style escapes.') }
        }
        if ($b -eq 10) { $line++ }
        if ($b -ne 13) { $out.Add($b) }
    }
    $n = $out.Count
    while ($n -gt 0 -and ($out[$n - 1] -eq 32 -or $out[$n - 1] -eq 9 -or $out[$n - 1] -eq 10)) { $n-- }
    if ($n -lt $out.Count) { $out.RemoveRange($n, $out.Count - $n) }
    return @{ Text = $out.ToArray(); Code = $null; Msg = $null }
}

function Wrap-Device([byte[]]$Text, [string]$TypeCode) {
    $ms = New-Object System.IO.MemoryStream
    $ascii = [Text.Encoding]::ASCII
    $parts = New-List
    [void]$parts.Add($ascii.GetBytes('ampf'))
    [void]$parts.Add([BitConverter]::GetBytes([uint32]4))
    [void]$parts.Add($ascii.GetBytes($TypeCode))
    [void]$parts.Add($ascii.GetBytes('meta'))
    [void]$parts.Add([BitConverter]::GetBytes([uint32]4))
    [void]$parts.Add([BitConverter]::GetBytes([uint32]0))
    [void]$parts.Add($ascii.GetBytes('ptch'))
    [void]$parts.Add([BitConverter]::GetBytes([uint32]($Text.Length + 2)))
    foreach ($part in $parts) { $ms.Write($part, 0, $part.Length) }
    $ms.Write($Text, 0, $Text.Length)
    $ms.WriteByte(10)
    $ms.WriteByte(0)
    return ,($ms.ToArray())
}

# ---------------------------------------------------------------- object table

function Get-NameArgs([string]$Text) {
    $name = ''
    $rest = New-List
    $first = $true
    foreach ($m in [regex]::Matches($Text, '"(?:[^"\\]|\\.)*"|\S+')) {
        $w = $m.Value
        if ($first) { $name = $w; $first = $false; continue }
        if ($w.StartsWith('@', [StringComparison]::Ordinal)) { break }
        [void]$rest.Add($w)
    }
    return @{ Name = $name; Args = $rest }
}

function Make-Types([string]$T, [int]$N) {
    $a = New-List
    $k = [math]::Min([math]::Max($N, 0), $MaxPorts + 1)
    for ($i = 0; $i -lt $k; $i++) { [void]$a.Add($T) }
    return ,$a
}

# Returns a hashtable: In, Out, Types (an ArrayList), or Code and Why.
function Get-Expected($Box) {
    $cls = Get-Prop $Box 'maxclass'
    if (-not (Is-Str $cls)) { return @{ Code = 'E_UNKNOWN_OBJECT'; Why = 'the box has no maxclass' } }
    if ($BoxTable.ContainsKey($cls)) {
        $e = $BoxTable[$cls]
        $types = New-List
        foreach ($t in $e['types']) { [void]$types.Add($t) }
        return @{ In = [int]$e['in']; Out = [int]$e['out']; Types = $types; Code = $null }
    }
    if ($cls -cne 'newobj') { return @{ Code = 'E_UNKNOWN_OBJECT'; Why = ("maxclass '" + $cls + "' is not in tools/objects.json") } }
    $text = Get-Prop $Box 'text'
    if (-not (Is-Str $text) -or $text.Trim().Length -eq 0) { return @{ Code = 'E_UNKNOWN_OBJECT'; Why = 'the object box has no text' } }
    $na = Get-NameArgs $text
    $name = $na.Name
    $words = $na.Args
    $n = $words.Count
    if (-not $ObjTable.ContainsKey($name)) { return @{ Code = 'E_UNKNOWN_OBJECT'; Why = ("'" + $name + "' is not in tools/objects.json") } }
    $entry = $ObjTable[$name]
    if (-not $entry.ContainsKey('rule')) {
        $types = New-List
        foreach ($t in $entry['types']) { [void]$types.Add($t) }
        return @{ In = [int]$entry['in']; Out = [int]$entry['out']; Types = $types; Code = $null }
    }
    $rule = [string]$entry['rule']
    $countArg = $null
    if ($n -gt 0) { $countArg = To-Count $words[0] }
    $ins = 0; $outs = 0; $types = $null
    if ($rule -ceq 'trigger') {
        if ($n -eq 0) { return @{ Code = 'E_ARGS'; Why = ("'" + $name + "' needs letters after it, for example 't b i'") } }
        $types = New-List
        foreach ($a in $words) {
            if ($a -ceq 'b') { [void]$types.Add('bang') }
            elseif ($a -ceq 'i') { [void]$types.Add('int') }
            elseif ($a -ceq 'f') { [void]$types.Add('float') }
            else { [void]$types.Add('') }
        }
        $ins = 1; $outs = $n
    } elseif ($rule -ceq 'makenote') {
        if ($n -ge 3) { $ins = 4; $outs = 3; $types = Make-Types 'float' 2; [void]$types.Add('int') }
        else { $ins = 3; $outs = 2; $types = Make-Types 'float' 2 }
    } elseif ($rule -ceq 'pack') {
        $ins = 2; if ($n -gt 0) { $ins = $n }
        $outs = 1; $types = Make-Types '' 1
    } elseif ($rule -ceq 'unpack') {
        $outs = 2; if ($n -gt 0) { $outs = $n }
        $ins = 1; $types = Make-Types '' $outs
    } elseif ($rule -ceq 'select') {
        $k = 2; if ($n -gt 0) { $k = $n + 1 }
        $ins = $k; $outs = $k; $types = Make-Types '' $k
    } elseif ($rule -ceq 'gate') {
        $k = 1; if ($null -ne $countArg) { $k = $countArg }
        $ins = 2; $outs = $k; $types = Make-Types '' $k
    } elseif ($rule -ceq 'switch') {
        $k = 2; if ($null -ne $countArg) { $k = $countArg }
        $ins = $k + 1; $outs = 1; $types = Make-Types '' 1
    } elseif ($rule -ceq 'expr') {
        $k = 0
        foreach ($m in [regex]::Matches($text, '\$[ifs]([0-9]{1,4})')) {
            $v = [int]$m.Groups[1].Value
            if ($v -gt $k) { $k = $v }
        }
        if ($k -eq 0) { $k = 1 }
        $ins = $k; $outs = 1; $types = Make-Types '' 1
    } elseif ($rule -ceq 'tapout') {
        $k = 1; if ($n -gt 0) { $k = $n }
        $ins = $k; $outs = $k; $types = Make-Types 'signal' $k
    } elseif ($rule -ceq 'selector') {
        $k = 1; if ($null -ne $countArg) { $k = $countArg }
        $ins = $k + 1; $outs = 1; $types = Make-Types 'signal' 1
    } elseif ($rule -ceq 'signalgate') {
        $k = 1; if ($null -ne $countArg) { $k = $countArg }
        $ins = 2; $outs = $k; $types = Make-Types 'signal' $k
    } else {
        return @{ Code = 'E_UNKNOWN_OBJECT'; Why = ("unknown rule '" + $rule + "' in tools/objects.json") }
    }
    if ($ins -lt 1 -or $outs -lt 1 -or $ins -gt $MaxPorts -or $outs -gt $MaxPorts) {
        return @{ Code = 'E_ARGS'; Why = ("'" + $text + "' would have " + $ins + " inlets and " + $outs + " outlets. Use between 1 and " + $MaxPorts) }
    }
    return @{ In = $ins; Out = $outs; Types = $types; Code = $null }
}

# ---------------------------------------------------------------- checks

function Check-Param($Box, $P, $LongNames) {
    $bid = [string]$Box['id']
    $saa = Get-Prop $Box 'saved_attribute_attributes'
    $vo = Get-Prop $saa 'valueof'
    if (-not (Is-One (Get-Prop $Box 'parameter_enable')) -or -not (Is-Obj $vo)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs ""parameter_enable"": 1 and a saved_attribute_attributes.valueof block, or Live cannot save or automate it")
        return
    }
    $long = Get-Prop $vo 'parameter_longname'
    $short = Get-Prop $vo 'parameter_shortname'
    if (-not (Is-Str $long) -or $long.Trim().Length -eq 0) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' has no parameter_longname (the name Live shows for automation)")
    } elseif ($LongNames.Contains($long)) {
        Add-Problem $P 'E_PARAM' ("two controls are both named '" + $long + "'. Each parameter_longname must be different")
    } else {
        [void]$LongNames.Add($long)
    }
    if (-not (Is-Str $short) -or $short.Trim().Length -eq 0) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' has no parameter_shortname (the label on the device)")
    } elseif ($short.Length -gt $MaxShort) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' label '" + $short + "' is longer than " + $MaxShort + " characters")
    }
    $ptype = Get-Prop $vo 'parameter_type'
    if (-not (Is-Int $ptype) -or -not ($ptype -eq 0 -or $ptype -eq 1 -or $ptype -eq 2)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' parameter_type must be 0 (decimal), 1 (whole number) or 2 (list of choices)")
        return
    }
    $init = Get-Prop $vo 'parameter_initial'
    if (-not (Is-One (Get-Prop $vo 'parameter_initial_enable')) -or -not (Is-List $init) -or $init.Length -ne 1 -or -not (Is-Num $init[0])) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs ""parameter_initial_enable"": 1 and ""parameter_initial"": [a number] (its default)")
        return
    }
    $iv = [double]$init[0]
    if ($ptype -eq 2) {
        $enum = Get-Prop $vo 'parameter_enum'
        $enumOk = (Is-List $enum) -and $enum.Length -gt 0
        if ($enumOk) { foreach ($e in $enum) { if (-not (Is-Str $e)) { $enumOk = $false } } }
        if (-not $enumOk) {
            Add-Problem $P 'E_PARAM' ("'" + $bid + "' is a list of choices but has no parameter_enum list of words")
            return
        }
        if ($iv -lt 0 -or $iv -gt ($enum.Length - 1)) {
            Add-Problem $P 'E_PARAM' ("'" + $bid + "' default " + $iv + " is not one of the " + $enum.Length + " choices")
        }
        return
    }
    $lo = Get-Prop $vo 'parameter_mmin'
    $hi = Get-Prop $vo 'parameter_mmax'
    if (-not (Is-Num $lo) -or -not (Is-Num $hi)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs a number for parameter_mmin and parameter_mmax (its range)")
        return
    }
    $dlo = [double]$lo; $dhi = [double]$hi
    if ($dlo -ge $dhi) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' range is empty: parameter_mmin " + $lo + " is not below parameter_mmax " + $hi)
    } elseif ($ptype -eq 1 -and ($dlo -lt 0 -or $dhi -gt 255)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' is a whole-number knob (parameter_type 1), which Live keeps between 0 and 255. Its range " + $lo + " to " + $hi + " does not fit: use parameter_type 0 (decimal) instead")
    } elseif ($iv -lt $dlo -or $iv -gt $dhi) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' default " + $iv + " is outside its range " + $lo + " to " + $hi)
    }
}

function Is-FourNumbers($V) {
    if (-not (Is-List $V) -or $V.Length -ne 4) { return $false }
    foreach ($x in $V) { if (-not (Is-Num $x)) { return $false } }
    return $true
}

function Find-Objects($Order, [string]$Name) {
    $found = New-List
    foreach ($b in $Order) {
        $t = Get-Prop $b 'text'
        $c = Get-Prop $b 'maxclass'
        if ((Is-Str $c) -and ($c -ceq 'newobj') -and (Is-Str $t)) {
            if ((Get-NameArgs $t).Name -ceq $Name) { [void]$found.Add($b) }
        }
    }
    return ,$found
}

function Check-Patcher([byte[]]$Text) {
    $P = New-Problems
    $str = [Text.Encoding]::ASCII.GetString($Text)
    try {
        $doc = Read-Json $str
    } catch {
        Add-Problem $P 'E_JSON' ('the file is not valid JSON: ' + $_.Exception.Message)
        return @{ P = $P; Code = $null }
    }
    $patcher = Get-Prop $doc 'patcher'
    $boxList = Get-Prop $patcher 'boxes'
    $lineList = Get-Prop $patcher 'lines'
    if (-not (Is-Obj $patcher) -or -not (Is-List $boxList) -or -not (Is-List $lineList)) {
        Add-Problem $P 'E_TOP' 'the file must be {"patcher": {... "boxes": [...], "lines": [...] ...}}'
        return @{ P = $P; Code = $null }
    }
    $amxdtype = Get-Prop (Get-Prop $patcher 'project') 'amxdtype'
    $key = ''
    if (Is-Int $amxdtype) { $key = $amxdtype.ToString([Globalization.CultureInfo]::InvariantCulture) }
    if (-not $TypeTable.ContainsKey($key)) {
        Add-Problem $P 'E_TYPE' 'patcher.project.amxdtype must be 1835887981 (MIDI effect), 1633771873 (audio effect) or 1768515945 (instrument)'
        return @{ P = $P; Code = $null }
    }
    $code = [string]$TypeTable[$key]['code']
    $kind = [string]$TypeTable[$key]['kind']

    $width = Get-Prop $patcher 'devicewidth'
    if (-not (Is-One (Get-Prop $patcher 'openinpresentation'))) {
        Add-Problem $P 'E_DEVICE' '"openinpresentation" must be 1 so Live shows the device view'
    }
    if (-not (Is-Num $width) -or [double]$width -le 0 -or [double]$width -gt $MaxWidth) {
        Add-Problem $P 'E_DEVICE' ('"devicewidth" must be a number above 0 and at most ' + $MaxWidth)
        $width = $null
    }

    $boxes = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    $order = New-List
    foreach ($item in $boxList) {
        $box = Get-Prop $item 'box'
        $bid = Get-Prop $box 'id'
        if (-not (Is-Obj $box) -or -not (Is-Str $bid) -or $bid.Length -eq 0) {
            Add-Problem $P 'E_ID' 'every entry in boxes must be {"box": {"id": "some-name", ...}}'
            continue
        }
        if ($boxes.ContainsKey($bid)) {
            Add-Problem $P 'E_ID_DUP' ("two boxes share the id '" + $bid + "'. Every id must be different")
            continue
        }
        $boxes[$bid] = $box
        [void]$order.Add($box)
    }

    $counts = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    $longNames = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    $shown = New-List
    foreach ($box in $order) {
        $bid = [string]$box['id']
        if ($box.ContainsKey('patcher')) {
            Add-Problem $P 'E_SUBPATCHER' ("'" + $bid + "' contains a sub-patcher. Keep the whole device in one flat patcher")
        }
        $exp = Get-Expected $box
        if ($null -ne $exp.Code) {
            Add-Problem $P $exp.Code ("'" + $bid + "': " + $exp.Why)
            continue
        }
        $counts[$bid] = $exp
        $cls = [string]$box['maxclass']
        $ni = Get-Prop $box 'numinlets'
        $no = Get-Prop $box 'numoutlets'
        if (-not (Is-Int $ni) -or -not (Is-Int $no) -or $ni -ne $exp.In -or $no -ne $exp.Out) {
            $label = Get-Prop $box 'text'
            if (-not (Is-Str $label)) { $label = $cls }
            Add-Problem $P 'E_COUNTS' ("'" + $bid + "' (" + $label + ") must have ""numinlets"": " + $exp.In + " and ""numoutlets"": " + $exp.Out)
        }
        if ($box.ContainsKey('outlettype')) {
            $ot = $box['outlettype']
            $otOk = (Is-List $ot) -and $ot.Length -eq $exp.Out
            if ($otOk) { foreach ($t in $ot) { if (-not (Is-Str $t)) { $otOk = $false } } }
            if (-not $otOk) {
                Add-Problem $P 'E_COUNTS' ("'" + $bid + "' outlettype must list " + $exp.Out + " words, one per outlet")
            }
        }
        if (-not (Is-FourNumbers (Get-Prop $box 'patching_rect'))) {
            Add-Problem $P 'E_LAYOUT' ("'" + $bid + "' needs ""patching_rect"": [x, y, width, height]")
        }
        if ($BoxTable.ContainsKey($cls) -and $BoxTable[$cls].ContainsKey('param')) {
            Check-Param $box $P $longNames
        }
        if (Is-One (Get-Prop $box 'presentation')) {
            $pr = Get-Prop $box 'presentation_rect'
            if (-not (Is-FourNumbers $pr)) {
                Add-Problem $P 'E_LAYOUT' ("'" + $bid + "' is shown on the device, so it needs ""presentation_rect"": [x, y, width, height]")
                continue
            }
            if (-not $cls.StartsWith('live.', [StringComparison]::Ordinal)) {
                Add-Problem $P 'E_LAYOUT' ("'" + $bid + "' is shown on the device but is not a live.* object, so it will not follow Live's colours")
            }
            $x = [double]$pr[0]; $y = [double]$pr[1]; $w = [double]$pr[2]; $h = [double]$pr[3]
            if ($x -lt 0 -or $y -lt 0 -or ($y + $h) -gt $DeviceHeight -or ($null -ne $width -and ($x + $w) -gt [double]$width)) {
                Add-Problem $P 'E_LAYOUT' ("'" + $bid + "' sits outside the device (width " + $width + ", height " + $DeviceHeight + ")")
            }
            [void]$shown.Add((New-Object PSObject -Property @{ Id = $bid; X = $x; Y = $y; W = $w; H = $h }))
        }
    }
    for ($i = 0; $i -lt $shown.Count; $i++) {
        for ($j = $i + 1; $j -lt $shown.Count; $j++) {
            $a = $shown[$i]; $b = $shown[$j]
            if ($a.X -lt ($b.X + $b.W) -and $b.X -lt ($a.X + $a.W) -and $a.Y -lt ($b.Y + $b.H) -and $b.Y -lt ($a.Y + $a.H)) {
                Add-Problem $P 'E_LAYOUT' ("'" + $a.Id + "' and '" + $b.Id + "' overlap on the device")
            }
        }
    }

    # patch cords
    $fan = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    $into = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    foreach ($item in $lineList) {
        $line = Get-Prop $item 'patchline'
        $src = Get-Prop $line 'source'
        $dst = Get-Prop $line 'destination'
        if (-not (Is-List $src) -or -not (Is-List $dst) -or $src.Length -ne 2 -or $dst.Length -ne 2 -or -not (Is-Str $src[0]) -or -not (Is-Str $dst[0])) {
            Add-Problem $P 'E_CORD_BOX' 'every entry in lines must be {"patchline": {"source": ["id", outlet], "destination": ["id", inlet]}}'
            continue
        }
        $sid = [string]$src[0]; $so = $src[1]
        $did = [string]$dst[0]; $di = $dst[1]
        $bad = $false
        foreach ($who in @($sid, $did)) {
            if (-not $boxes.ContainsKey($who)) {
                Add-Problem $P 'E_CORD_BOX' ("a patch cord connects to '" + $who + "', but there is no box with that id")
                $bad = $true
            }
        }
        if ($bad -or -not $counts.ContainsKey($sid) -or -not $counts.ContainsKey($did)) { continue }
        $souts = $counts[$sid].Out
        $dins = $counts[$did].In
        if (-not (Is-Int $so) -or $so -lt 0 -or $so -ge $souts) {
            Add-Problem $P 'E_CORD_PORT' ("cord from '" + $sid + "' outlet " + $so + ", but it has " + $souts + " outlet(s), numbered 0 to " + ($souts - 1))
            continue
        }
        if (-not (Is-Int $di) -or $di -lt 0 -or $di -ge $dins) {
            Add-Problem $P 'E_CORD_PORT' ("cord into '" + $did + "' inlet " + $di + ", but it has " + $dins + " inlet(s), numbered 0 to " + ($dins - 1))
            continue
        }
        $ik = $did + '|' + $di
        if (-not $into.ContainsKey($ik)) { $into[$ik] = New-List }
        [void]$into[$ik].Add($sid)
        $stype = [string]($counts[$sid].Types[[int]$so])
        if ($stype -cne 'signal') {
            $fk = $sid + '|' + $so
            if (-not $fan.ContainsKey($fk)) { $fan[$fk] = New-List }
            [void]$fan[$fk].Add([int]$di)
        }
    }
    foreach ($fk in $fan.Keys) {
        $dests = $fan[$fk]
        if ($dests.Count -gt 1 -and $dests.Contains(0)) {
            $parts = $fk.Split('|')
            Add-Problem $P 'E_FANOUT' ("'" + $parts[0] + "' outlet " + $parts[1] + " goes to " + $dests.Count + " places, including a left (hot) inlet. Max does not promise an order, so put a trigger in between (for example 't b b' or 't f f') and wire its right outlet to whatever must happen first")
        }
    }

    # what each kind of device must have
    if ($code -ceq 'mmmm') {
        if ((Find-Objects $order 'midiout').Count -eq 0) { Add-Problem $P 'E_IO' 'a MIDI effect needs a midiout object to send notes to Live' }
        foreach ($name in @('plugin~', 'plugout~')) {
            if ((Find-Objects $order $name).Count -gt 0) { Add-Problem $P 'E_IO' ('a MIDI effect cannot use ' + $name + '. Make an audio effect or an instrument instead') }
        }
    }
    if ($code -ceq 'aaaa') {
        if ((Find-Objects $order 'plugin~').Count -eq 0) { Add-Problem $P 'E_IO' 'an audio effect needs plugin~ to get audio from Live' }
        foreach ($name in @('midiin', 'midiout')) {
            if ((Find-Objects $order $name).Count -gt 0) { Add-Problem $P 'E_IO' ('an audio effect cannot use ' + $name) }
        }
    }
    if ($code -ceq 'iiii') {
        if ((Find-Objects $order 'midiin').Count -eq 0) { Add-Problem $P 'E_IO' 'an instrument needs midiin to get notes from Live' }
        if ((Find-Objects $order 'midiout').Count -gt 0 -or (Find-Objects $order 'plugin~').Count -gt 0) { Add-Problem $P 'E_IO' 'an instrument cannot use midiout or plugin~' }
    }
    if ($code -ceq 'aaaa' -or $code -ceq 'iiii') {
        $outs = Find-Objects $order 'plugout~'
        if ($outs.Count -ne 1) { Add-Problem $P 'E_IO' ('an ' + $kind + ' needs exactly one plugout~ (it has ' + $outs.Count + ')') }
        foreach ($box in $outs) {
            foreach ($inlet in @(0, 1)) {
                if (-not $into.ContainsKey(([string]$box['id']) + '|' + $inlet)) {
                    $side = 'left'; if ($inlet -eq 1) { $side = 'right' }
                    Add-Problem $P 'E_IO' ('plugout~ inlet ' + $inlet + ' (' + $side + ' channel) has no cord, so that side is silent')
                }
            }
        }
    }
    if ($code -ceq 'iiii') {
        foreach ($box in (Find-Objects $order 'plugout~')) {
            foreach ($inlet in @(0, 1)) {
                $ik = ([string]$box['id']) + '|' + $inlet
                if (-not $into.ContainsKey($ik)) { continue }
                foreach ($sid in $into[$ik]) {
                    $st = Get-Prop $boxes[$sid] 'text'
                    if (-not (Is-Str $st)) { $st = '' }
                    $na = Get-NameArgs $st
                    $ok = ($na.Name -ceq 'clip~') -and ($na.Args.Count -eq 2)
                    if ($ok) {
                        $lo = To-Number $na.Args[0]
                        $hi = To-Number $na.Args[1]
                        $ok = ($null -ne $lo) -and ($null -ne $hi) -and (-1.0 -le $lo) -and ($lo -lt $hi) -and ($hi -le 1.0)
                    }
                    if (-not $ok) {
                        Add-Problem $P 'E_SAFETY' ("instrument output must come straight from a limiter such as 'clip~ -0.5 0.5' (numbers between -1 and 1). '" + $sid + "' feeds plugout~ directly")
                        continue
                    }
                    foreach ($bound in @(1, 2)) {
                        if ($into.ContainsKey($sid + '|' + $bound)) {
                            Add-Problem $P 'E_SAFETY' ("the limiter '" + $sid + "' must keep its fixed numbers. Nothing may be wired into its inlet " + $bound)
                        }
                    }
                }
            }
        }
    }
    return @{ P = $P; Code = $code }
}

function Internal-Problem($Err) {
    $P = New-Problems
    Add-Problem $P 'E_INTERNAL' ('the checker itself failed (' + $Err.Exception.Message + '). Please report this.')
    return ,$P
}

function Build-Bytes([byte[]]$Raw) {
    $norm = Normalize-Source $Raw
    if ($null -ne $norm.Code) {
        $P = New-Problems
        Add-Problem $P $norm.Code $norm.Msg
        return @{ P = $P; Data = $null }
    }
    try {
        $r = Check-Patcher $norm.Text
    } catch {
        return @{ P = (Internal-Problem $_); Data = $null }
    }
    if ($r.P.Count -gt 0) { return @{ P = $r.P; Data = $null } }
    return @{ P = $r.P; Data = (Wrap-Device $norm.Text $r.Code) }
}

function Verify-Inner([byte[]]$Data) {
    $P = New-Problems
    $ascii = [Text.Encoding]::ASCII
    if ($Data.Length -lt 34 -or $ascii.GetString($Data, 0, 4) -cne 'ampf' -or $ascii.GetString($Data, 12, 4) -cne 'meta' -or $ascii.GetString($Data, 24, 4) -cne 'ptch') {
        Add-Problem $P 'E_HEADER' 'this is not a plain .amxd file (the first 32 bytes are wrong)'
        return ,$P
    }
    if ([BitConverter]::ToUInt32($Data, 4) -ne 4 -or [BitConverter]::ToUInt32($Data, 16) -ne 4 -or [BitConverter]::ToUInt32($Data, 20) -ne 0) {
        Add-Problem $P 'E_HEADER' 'the header fields are not the ones this tool writes'
    }
    $code = $ascii.GetString($Data, 8, 4)
    $size = [BitConverter]::ToUInt32($Data, 28)
    if ($size -ne ($Data.Length - 32)) {
        Add-Problem $P 'E_SIZE' ('the header says the patcher is ' + $size + ' bytes, but ' + ($Data.Length - 32) + ' bytes follow it')
        return ,$P
    }
    if ($Data[$Data.Length - 2] -ne 10 -or $Data[$Data.Length - 1] -ne 0) {
        Add-Problem $P 'E_SIZE' 'the file must end with a newline and a zero byte'
        return ,$P
    }
    $body = New-Object byte[] ($Data.Length - 34)
    [Array]::Copy($Data, 32, $body, 0, $Data.Length - 34)
    $norm = Normalize-Source $body
    if ($null -ne $norm.Code) {
        Add-Problem $P $norm.Code $norm.Msg
        return ,$P
    }
    $r = Check-Patcher $norm.Text
    foreach ($item in $r.P) { [void]$P.Add($item) }
    if ($null -ne $r.Code -and $r.Code -cne $code) {
        Add-Problem $P 'E_TYPE' ("the header says '" + $code + "' but the patcher says '" + $r.Code + "'")
    }
    return ,$P
}

function Verify-Amxd([byte[]]$Data) {
    try {
        $P = Verify-Inner $Data
    } catch {
        $P = Internal-Problem $_
    }
    return ,$P
}

# ---------------------------------------------------------------- commands

function Show-Report([string]$Name, $P) {
    foreach ($item in $P) { Write-Host ('  ' + $item.Code + '  ' + $item.Msg) }
    if ($P.Count -gt 0) { Write-Host ('FAILED ' + $Name + ' (' + $P.Count + ' problem(s))') }
}

function Get-Sources {
    $list = New-List
    foreach ($f in (Get-ChildItem -LiteralPath $Devices -Filter '*.json' | Sort-Object Name)) { [void]$list.Add($f.FullName) }
    return ,$list
}

function Get-OutPath([string]$Src) {
    return $Src.Substring(0, $Src.Length - 5) + '.amxd'
}

function Same-Bytes([byte[]]$A, [byte[]]$B) {
    return ([Convert]::ToBase64String($A) -ceq [Convert]::ToBase64String($B))
}

function Full-Path([string]$Path) {
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path (Get-Location).ProviderPath $Path))
}

function Cmd-Build($Paths) {
    $failed = 0
    foreach ($given in $Paths) {
        $src = Full-Path ([string]$given)
        $name = [IO.Path]::GetFileName($src)
        if (-not [IO.File]::Exists($src)) { Write-Host ('  E_FILE  ' + $src + ' was not found'); $failed++; continue }
        $r = Build-Bytes ([IO.File]::ReadAllBytes($src))
        if ($null -eq $r.Data) { Show-Report $name $r.P; $failed++; continue }
        $dest = Get-OutPath $src
        [IO.File]::WriteAllBytes($dest, $r.Data)
        $again = Verify-Amxd ([IO.File]::ReadAllBytes($dest))
        if ($again.Count -gt 0) { Show-Report ([IO.Path]::GetFileName($dest)) $again; $failed++; continue }
        Write-Host ('ok  ' + $dest + '  (' + $r.Data.Length + ' bytes)')
    }
    if ($failed -gt 0) { return 1 }
    return 0
}

function Cmd-Check {
    $failed = 0
    foreach ($src in (Get-Sources)) {
        $name = [IO.Path]::GetFileName($src)
        $r = Build-Bytes ([IO.File]::ReadAllBytes($src))
        if ($null -eq $r.Data) { Show-Report $name $r.P; $failed++; continue }
        $dest = Get-OutPath $src
        if (-not [IO.File]::Exists($dest) -or -not (Same-Bytes ([IO.File]::ReadAllBytes($dest)) $r.Data)) {
            Write-Host ('  E_STALE  ' + [IO.Path]::GetFileName($dest) + ' does not match its source. Build it again.')
            $failed++
            continue
        }
        Write-Host ('ok  ' + $name)
    }
    if ($failed -gt 0) { return 1 }
    return 0
}

function Cmd-Verify([string]$Path) {
    $Path = Full-Path $Path
    if (-not [IO.File]::Exists($Path)) { Write-Host ('  E_FILE  ' + $Path + ' was not found'); return 1 }
    $P = Verify-Amxd ([IO.File]::ReadAllBytes($Path))
    if ($P.Count -gt 0) { Show-Report ([IO.Path]::GetFileName($Path)) $P; return 1 }
    Write-Host ('ok  ' + [IO.Path]::GetFileName($Path))
    return 0
}

function Cmd-Test {
    $tests = Join-Path $Root 'tests'
    $cases = (Read-Json ([IO.File]::ReadAllText((Join-Path $tests 'cases.json'))))['cases']
    $failed = 0
    foreach ($case in $cases) {
        $file = [string]$case['file']
        $want = [string]$case['expect']
        $path = Join-Path $tests $file
        $raw = [IO.File]::ReadAllBytes($path)
        $got = New-List
        if ($path.EndsWith('.amxd')) {
            foreach ($item in (Verify-Amxd $raw)) { [void]$got.Add($item.Code) }
        } else {
            foreach ($item in (Build-Bytes $raw).P) { [void]$got.Add($item.Code) }
        }
        if ($want -ceq 'ok') { $good = ($got.Count -eq 0) }
        else { $good = ($got -ccontains $want) -and -not ($got -ccontains 'E_INTERNAL') }
        if ($good) {
            if ($want -ceq 'ok') { Write-Host ('ok  ' + $file + '  accepted') } else { Write-Host ('ok  ' + $file + '  caught ' + $want) }
        } else {
            $seen = 'no problems'
            if ($got.Count -gt 0) { $seen = ($got -join ' ') }
            Write-Host ('FAIL  ' + $file + '  expected ' + $want + ', got ' + $seen)
            $failed++
        }
    }
    foreach ($src in (Get-Sources)) {
        $raw = [IO.File]::ReadAllBytes($src)
        $crlf = [Text.Encoding]::ASCII.GetBytes(([Text.Encoding]::ASCII.GetString($raw).Replace("`r`n", "`n").Replace("`n", "`r`n")))
        $a = Build-Bytes $raw
        $b = Build-Bytes $crlf
        $name = [IO.Path]::GetFileName($src)
        if ($null -eq $a.Data -or $null -eq $b.Data -or -not (Same-Bytes $a.Data $b.Data)) {
            Write-Host ('FAIL  ' + $name + '  does not build the same way with Windows line endings')
            $failed++
        } else {
            Write-Host ('ok  ' + $name + '  builds, same bytes with Windows line endings')
        }
    }
    Write-Host ($failed.ToString() + ' problem(s)')
    if ($failed -gt 0) { return 1 }
    return 0
}

$argList = @($args)
$status = 2
if ($argList.Count -eq 0) {
    $status = Cmd-Build (Get-Sources)
} elseif ($argList.Count -eq 1 -and $argList[0] -ceq 'check') {
    $status = Cmd-Check
} elseif ($argList.Count -eq 1 -and $argList[0] -ceq 'test') {
    $status = Cmd-Test
} elseif ($argList.Count -eq 2 -and $argList[0] -ceq 'verify') {
    $status = Cmd-Verify $argList[1]
} else {
    $allJson = $true
    foreach ($a in $argList) { if (-not ([string]$a).EndsWith('.json')) { $allJson = $false } }
    if ($allJson) {
        $status = Cmd-Build $argList
    } else {
        Write-Host 'Use: build.ps1 | build.ps1 "devices/Name.json" | build.ps1 check | build.ps1 verify "file.amxd" | build.ps1 test'
    }
}
exit $status
