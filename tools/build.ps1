# Build and check Max for Live devices on Windows. Same job as tools/build.py,
# written for Windows PowerShell 5.1 with nothing extra installed.
#
# Each device has one source file, devices\<Name>.json. That file IS the Max
# patcher. This script checks it, then writes devices\<Name>.amxd: a 32 byte
# header, the source text, and a newline plus a zero byte. It writes the exact
# same bytes as build.py.
#
# Use (from the project folder):
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\build.ps1
#       check and build every device
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\build.ps1 "devices\Name.json"
#       check and build one device
#   ... tools\build.ps1 check            check every device and its .amxd
#   ... tools\build.ps1 verify "x.amxd"  check a finished .amxd file
#   ... tools\build.ps1 test             run the self tests

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Devices = Join-Path $Root 'devices'
$Table = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $Root 'tools\objects.json')))

function New-Dict {
    return ,(New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal))
}

function Get-Prop($Obj, [string]$Name) {
    if ($null -eq $Obj) { return $null }
    if (-not ($Obj -is [System.Management.Automation.PSCustomObject])) { return $null }
    foreach ($p in $Obj.PSObject.Properties) {
        if ($p.Name -ceq $Name) {
            if ($null -eq $p.Value) { return $null }
            return ,$p.Value
        }
    }
    return $null
}

function Has-Prop($Obj, [string]$Name) {
    if ($null -eq $Obj) { return $false }
    if (-not ($Obj -is [System.Management.Automation.PSCustomObject])) { return $false }
    foreach ($p in $Obj.PSObject.Properties) { if ($p.Name -ceq $Name) { return $true } }
    return $false
}

function Is-Num($V) {
    if ($null -eq $V) { return $false }
    return ($V -is [int]) -or ($V -is [long]) -or ($V -is [double]) -or ($V -is [decimal]) -or ($V -is [single])
}

function Is-Int($V) {
    if ($null -eq $V) { return $false }
    return ($V -is [int]) -or ($V -is [long])
}

function Is-List($V) {
    if ($null -eq $V) { return $false }
    return ($V -is [System.Array])
}

function Is-Obj($V) {
    if ($null -eq $V) { return $false }
    return ($V -is [System.Management.Automation.PSCustomObject])
}

# Table lookups, case-sensitive like Max.
$BoxTable = New-Dict
foreach ($p in $Table.boxes.PSObject.Properties) { $BoxTable[$p.Name] = $p.Value }
$ObjTable = New-Dict
foreach ($p in $Table.objects.PSObject.Properties) { $ObjTable[$p.Name] = $p.Value }
$TypeTable = New-Dict
foreach ($p in $Table.types.PSObject.Properties) { $TypeTable[$p.Name] = $p.Value }
$DeviceHeight = [double]$Table.device_height
$MaxWidth = [double]$Table.max_device_width
$MaxShort = [int]$Table.max_short_name

function Add-Problem($P, [string]$Code, [string]$Msg) {
    [void]$P.Add((New-Object PSObject -Property @{ Code = $Code; Msg = $Msg }))
}

function New-Problems {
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

function Get-Header([string]$TypeCode, [int]$BodyLen) {
    $ms = New-Object System.IO.MemoryStream
    $parts = @(
        [Text.Encoding]::ASCII.GetBytes('ampf'),
        [BitConverter]::GetBytes([uint32]4),
        [Text.Encoding]::ASCII.GetBytes($TypeCode),
        [Text.Encoding]::ASCII.GetBytes('meta'),
        [BitConverter]::GetBytes([uint32]4),
        [BitConverter]::GetBytes([uint32]0),
        [Text.Encoding]::ASCII.GetBytes('ptch'),
        [BitConverter]::GetBytes([uint32]$BodyLen)
    )
    foreach ($part in $parts) { $ms.Write($part, 0, $part.Length) }
    return ,($ms.ToArray())
}

function Wrap-Device([byte[]]$Text, [string]$TypeCode) {
    $head = Get-Header $TypeCode ($Text.Length + 2)
    $ms = New-Object System.IO.MemoryStream
    $ms.Write($head, 0, $head.Length)
    $ms.Write($Text, 0, $Text.Length)
    $ms.WriteByte(10)
    $ms.WriteByte(0)
    return ,($ms.ToArray())
}

# ---------------------------------------------------------------- object table

function Get-Words([string]$Text) {
    $list = New-Object System.Collections.ArrayList
    foreach ($m in [regex]::Matches($Text, '"(?:[^"\\]|\\.)*"|\S+')) { [void]$list.Add($m.Value) }
    return ,$list
}

function Get-NameArgs([string]$Text) {
    $words = Get-Words $Text
    $name = ''
    if ($words.Count -gt 0) { $name = $words[0] }
    $rest = New-Object System.Collections.ArrayList
    for ($i = 1; $i -lt $words.Count; $i++) {
        if ($words[$i].StartsWith('@')) { break }
        [void]$rest.Add($words[$i])
    }
    return @{ Name = $name; Args = $rest }
}

function To-Double([string]$Word) {
    $d = 0.0
    $ok = [double]::TryParse($Word, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)
    if ($ok) { return $d }
    return $null
}

function To-Int([string]$Word, [int]$Fallback) {
    $d = To-Double $Word
    if ($null -eq $d) { return $Fallback }
    return [int][math]::Truncate($d)
}

function Repeat-Type([string]$T, [int]$N) {
    $a = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $N; $i++) { [void]$a.Add($T) }
    return ,$a
}

function Get-Expected($Box) {
    $cls = [string](Get-Prop $Box 'maxclass')
    if ($BoxTable.ContainsKey($cls)) {
        $e = $BoxTable[$cls]
        return @{ In = [int](Get-Prop $e 'in'); Out = [int](Get-Prop $e 'out'); Types = @(Get-Prop $e 'types'); Why = $null }
    }
    if ($cls -cne 'newobj') { return @{ Why = ("maxclass '" + $cls + "' is not in tools/objects.json") } }
    $text = Get-Prop $Box 'text'
    if (-not ($text -is [string]) -or $text.Trim().Length -eq 0) { return @{ Why = 'object box has no text' } }
    $na = Get-NameArgs $text
    $name = $na.Name
    $argv = $na.Args
    $n = $argv.Count
    if (-not $ObjTable.ContainsKey($name)) { return @{ Why = ("'" + $name + "' is not in tools/objects.json") } }
    $entry = $ObjTable[$name]
    $rule = Get-Prop $entry 'rule'
    if ($null -eq $rule) {
        return @{ In = [int](Get-Prop $entry 'in'); Out = [int](Get-Prop $entry 'out'); Types = @(Get-Prop $entry 'types'); Why = $null }
    }
    switch -CaseSensitive ($rule) {
        'trigger' {
            if ($n -eq 0) { return @{ Why = ("'" + $name + "' needs letters after it, for example 't b i'") } }
            $types = New-Object System.Collections.ArrayList
            foreach ($a in $argv) {
                if ($a -ceq 'b') { [void]$types.Add('bang') }
                elseif ($a -ceq 'i') { [void]$types.Add('int') }
                elseif ($a -ceq 'f') { [void]$types.Add('float') }
                else { [void]$types.Add('') }
            }
            return @{ In = 1; Out = $n; Types = @($types); Why = $null }
        }
        'makenote' {
            if ($n -ge 3) { return @{ In = 4; Out = 3; Types = @('float', 'float', 'int'); Why = $null } }
            return @{ In = 3; Out = 2; Types = @('float', 'float'); Why = $null }
        }
        'pack' {
            $k = 2; if ($n -gt 0) { $k = $n }
            return @{ In = $k; Out = 1; Types = @(''); Why = $null }
        }
        'unpack' {
            $k = 2; if ($n -gt 0) { $k = $n }
            return @{ In = 1; Out = $k; Types = @(Repeat-Type '' $k); Why = $null }
        }
        'select' {
            $k = 2; if ($n -gt 0) { $k = $n + 1 }
            return @{ In = $k; Out = $k; Types = @(Repeat-Type '' $k); Why = $null }
        }
        'gate' {
            $k = 1; if ($n -gt 0) { $k = To-Int $argv[0] 1 }
            return @{ In = 2; Out = $k; Types = @(Repeat-Type '' $k); Why = $null }
        }
        'switch' {
            $k = 2; if ($n -gt 0) { $k = To-Int $argv[0] 2 }
            return @{ In = $k + 1; Out = 1; Types = @(''); Why = $null }
        }
        'expr' {
            $k = 0
            foreach ($m in [regex]::Matches($text, '\$[ifs](\d+)')) {
                $v = [int]$m.Groups[1].Value
                if ($v -gt $k) { $k = $v }
            }
            if ($k -eq 0) { $k = 1 }
            return @{ In = $k; Out = 1; Types = @(''); Why = $null }
        }
        'tapout' {
            $k = 1; if ($n -gt 0) { $k = $n }
            return @{ In = $k; Out = $k; Types = @(Repeat-Type 'signal' $k); Why = $null }
        }
        'selector' {
            $k = 1; if ($n -gt 0) { $k = To-Int $argv[0] 1 }
            return @{ In = $k + 1; Out = 1; Types = @('signal'); Why = $null }
        }
        'signalgate' {
            $k = 1; if ($n -gt 0) { $k = To-Int $argv[0] 1 }
            return @{ In = 2; Out = $k; Types = @(Repeat-Type 'signal' $k); Why = $null }
        }
    }
    return @{ Why = ("unknown rule '" + $rule + "' in tools/objects.json") }
}

# ---------------------------------------------------------------- checks

function Check-Param($Box, $P, $LongNames) {
    $bid = [string](Get-Prop $Box 'id')
    $saa = Get-Prop $Box 'saved_attribute_attributes'
    $vo = Get-Prop $saa 'valueof'
    $enable = Get-Prop $Box 'parameter_enable'
    if (-not ((Is-Num $enable) -and $enable -eq 1) -or -not (Is-Obj $vo)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs ""parameter_enable"": 1 and a saved_attribute_attributes.valueof block, or Live cannot save or automate it")
        return
    }
    $long = Get-Prop $vo 'parameter_longname'
    $short = Get-Prop $vo 'parameter_shortname'
    if (-not ($long -is [string]) -or $long.Trim().Length -eq 0) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' has no parameter_longname (the name Live shows for automation)")
    } elseif ($LongNames.Contains($long)) {
        Add-Problem $P 'E_PARAM' ("two controls are both named '" + $long + "'. Each parameter_longname must be different")
    } else {
        [void]$LongNames.Add($long)
    }
    if (-not ($short -is [string]) -or $short.Trim().Length -eq 0) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' has no parameter_shortname (the label on the device)")
    } elseif ($short.Length -gt $MaxShort) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' label '" + $short + "' is longer than " + $MaxShort + " characters")
    }
    $ptype = Get-Prop $vo 'parameter_type'
    if (-not (Is-Num $ptype) -or -not ($ptype -eq 0 -or $ptype -eq 1 -or $ptype -eq 2)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' parameter_type must be 0 (decimal), 1 (whole number) or 2 (list of choices)")
        return
    }
    $init = Get-Prop $vo 'parameter_initial'
    $ie = Get-Prop $vo 'parameter_initial_enable'
    if (-not ((Is-Num $ie) -and $ie -eq 1) -or -not (Is-List $init) -or $init.Count -ne 1 -or -not (Is-Num $init[0])) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs ""parameter_initial_enable"": 1 and ""parameter_initial"": [a number] (its default)")
        return
    }
    $iv = [double]$init[0]
    if ($ptype -eq 2) {
        $enum = Get-Prop $vo 'parameter_enum'
        if (-not (Is-List $enum) -or $enum.Count -eq 0) {
            Add-Problem $P 'E_PARAM' ("'" + $bid + "' is a list of choices but has no parameter_enum")
            return
        }
        if ($iv -lt 0 -or $iv -gt ($enum.Count - 1)) {
            Add-Problem $P 'E_PARAM' ("'" + $bid + "' default " + $iv + " is not one of the " + $enum.Count + " choices")
        }
        return
    }
    $lo = Get-Prop $vo 'parameter_mmin'
    $hi = Get-Prop $vo 'parameter_mmax'
    if (-not (Is-Num $lo) -or -not (Is-Num $hi)) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' needs a number for parameter_mmin and parameter_mmax (its range)")
        return
    }
    if ([double]$lo -ge [double]$hi) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' range is empty: parameter_mmin " + $lo + " is not below parameter_mmax " + $hi)
    } elseif ($iv -lt [double]$lo -or $iv -gt [double]$hi) {
        Add-Problem $P 'E_PARAM' ("'" + $bid + "' default " + $iv + " is outside its range " + $lo + " to " + $hi)
    }
}

function Find-Objects($Order, [string]$Name) {
    $found = New-Object System.Collections.ArrayList
    foreach ($b in $Order) {
        if ((Get-Prop $b 'maxclass') -ceq 'newobj') {
            $t = Get-Prop $b 'text'
            if ($t -is [string]) {
                $na = Get-NameArgs $t
                if ($na.Name -ceq $Name) { [void]$found.Add($b) }
            }
        }
    }
    return ,$found
}

function Check-Patcher([byte[]]$Text) {
    $P = New-Problems
    $str = [Text.Encoding]::ASCII.GetString($Text)
    try {
        $doc = ConvertFrom-Json -InputObject $str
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
    $project = Get-Prop $patcher 'project'
    $amxdtype = Get-Prop $project 'amxdtype'
    $key = ''
    if (Is-Num $amxdtype) { $key = ([long]$amxdtype).ToString([Globalization.CultureInfo]::InvariantCulture) }
    if (-not $TypeTable.ContainsKey($key)) {
        Add-Problem $P 'E_TYPE' 'patcher.project.amxdtype must be 1835887981 (MIDI effect), 1633771873 (audio effect) or 1768515945 (instrument)'
        return @{ P = $P; Code = $null }
    }
    $tinfo = $TypeTable[$key]
    $code = [string]$tinfo.code
    $kind = [string]$tinfo.kind

    $width = Get-Prop $patcher 'devicewidth'
    $oip = Get-Prop $patcher 'openinpresentation'
    if (-not ((Is-Num $oip) -and $oip -eq 1)) {
        Add-Problem $P 'E_DEVICE' '"openinpresentation" must be 1 so Live shows the device view'
    }
    if (-not (Is-Num $width) -or [double]$width -le 0 -or [double]$width -gt $MaxWidth) {
        Add-Problem $P 'E_DEVICE' ('"devicewidth" must be a number above 0 and at most ' + $MaxWidth)
        $width = $null
    }

    $boxes = New-Dict
    $order = New-Object System.Collections.ArrayList
    foreach ($item in $boxList) {
        $box = Get-Prop $item 'box'
        $bid = Get-Prop $box 'id'
        if (-not (Is-Obj $box) -or -not ($bid -is [string]) -or $bid.Length -eq 0) {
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

    $counts = New-Dict
    $longNames = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    $shown = New-Object System.Collections.ArrayList
    foreach ($box in $order) {
        $bid = [string](Get-Prop $box 'id')
        $cls = [string](Get-Prop $box 'maxclass')
        if (Has-Prop $box 'patcher') {
            Add-Problem $P 'E_SUBPATCHER' ("'" + $bid + "' contains a sub-patcher. Keep the whole device in one flat patcher")
        }
        $exp = Get-Expected $box
        if ($null -ne $exp.Why) {
            Add-Problem $P 'E_UNKNOWN_OBJECT' ("'" + $bid + "': " + $exp.Why)
            continue
        }
        $counts[$bid] = $exp
        $ni = Get-Prop $box 'numinlets'
        $no = Get-Prop $box 'numoutlets'
        if (-not (Is-Num $ni) -or -not (Is-Num $no) -or $ni -ne $exp.In -or $no -ne $exp.Out) {
            $label = Get-Prop $box 'text'
            if ($null -eq $label) { $label = $cls }
            Add-Problem $P 'E_COUNTS' ("'" + $bid + "' (" + $label + ") must have ""numinlets"": " + $exp.In + " and ""numoutlets"": " + $exp.Out)
        }
        if (Has-Prop $box 'outlettype') {
            $ot = Get-Prop $box 'outlettype'
            if (-not (Is-List $ot) -or $ot.Count -ne $exp.Out) {
                Add-Problem $P 'E_COUNTS' ("'" + $bid + "' outlettype must list " + $exp.Out + " entries, one per outlet")
            }
        }
        $rect = Get-Prop $box 'patching_rect'
        $rectOk = (Is-List $rect) -and $rect.Count -eq 4
        if ($rectOk) { foreach ($v in $rect) { if (-not (Is-Num $v)) { $rectOk = $false } } }
        if (-not $rectOk) {
            Add-Problem $P 'E_LAYOUT' ("'" + $bid + "' needs ""patching_rect"": [x, y, width, height]")
        }
        if ($BoxTable.ContainsKey($cls) -and (Has-Prop $BoxTable[$cls] 'param')) {
            Check-Param $box $P $longNames
        }
        $pres = Get-Prop $box 'presentation'
        if ((Is-Num $pres) -and $pres -eq 1) {
            $pr = Get-Prop $box 'presentation_rect'
            $prOk = (Is-List $pr) -and $pr.Count -eq 4
            if ($prOk) { foreach ($v in $pr) { if (-not (Is-Num $v)) { $prOk = $false } } }
            if (-not $prOk) {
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
            [void]$shown.Add(@($bid, $x, $y, $w, $h))
        }
    }
    for ($i = 0; $i -lt $shown.Count; $i++) {
        for ($j = $i + 1; $j -lt $shown.Count; $j++) {
            $a = $shown[$i]; $b = $shown[$j]
            if ($a[1] -lt ($b[1] + $b[3]) -and $b[1] -lt ($a[1] + $a[3]) -and $a[2] -lt ($b[2] + $b[4]) -and $b[2] -lt ($a[2] + $a[4])) {
                Add-Problem $P 'E_LAYOUT' ("'" + $a[0] + "' and '" + $b[0] + "' overlap on the device")
            }
        }
    }

    # patch cords
    $hot = New-Dict
    $into = New-Dict
    foreach ($item in $lineList) {
        $line = Get-Prop $item 'patchline'
        $src = Get-Prop $line 'source'
        $dst = Get-Prop $line 'destination'
        if (-not (Is-List $src) -or -not (Is-List $dst) -or $src.Count -ne 2 -or $dst.Count -ne 2) {
            Add-Problem $P 'E_CORD_BOX' 'every entry in lines must be {"patchline": {"source": [id, outlet], "destination": [id, inlet]}}'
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
        if (-not $into.ContainsKey($ik)) { $into[$ik] = New-Object System.Collections.ArrayList }
        [void]$into[$ik].Add($sid)
        $stype = [string](@($counts[$sid].Types)[[int]$so])
        if ($di -eq 0 -and $stype -cne 'signal') {
            $hk = $sid + '|' + $so
            if (-not $hot.ContainsKey($hk)) { $hot[$hk] = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal) }
            [void]$hot[$hk].Add($did)
        }
    }
    foreach ($hk in $hot.Keys) {
        if ($hot[$hk].Count -gt 1) {
            $parts = $hk.Split('|')
            Add-Problem $P 'E_FANOUT' ("'" + $parts[0] + "' outlet " + $parts[1] + " goes to the left inlet of " + $hot[$hk].Count + " boxes. The order is not defined, so put a trigger (for example 't b b' or 't f f') in between")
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
                if (-not $into.ContainsKey(([string](Get-Prop $box 'id')) + '|' + $inlet)) {
                    $side = 'left'; if ($inlet -eq 1) { $side = 'right' }
                    Add-Problem $P 'E_IO' ('plugout~ inlet ' + $inlet + ' (' + $side + ' channel) has no cord, so that side is silent')
                }
            }
        }
    }
    if ($code -ceq 'iiii') {
        foreach ($box in (Find-Objects $order 'plugout~')) {
            foreach ($inlet in @(0, 1)) {
                $ik = ([string](Get-Prop $box 'id')) + '|' + $inlet
                if (-not $into.ContainsKey($ik)) { continue }
                foreach ($sid in $into[$ik]) {
                    $st = Get-Prop $boxes[$sid] 'text'
                    if (-not ($st -is [string])) { $st = '' }
                    $na = Get-NameArgs $st
                    $ok = ($na.Name -ceq 'clip~') -and ($na.Args.Count -eq 2)
                    if ($ok) {
                        $lo = To-Double $na.Args[0]
                        $hi = To-Double $na.Args[1]
                        $ok = ($null -ne $lo) -and ($null -ne $hi) -and (-1.0 -le $lo) -and ($lo -lt $hi) -and ($hi -le 1.0)
                    }
                    if (-not $ok) {
                        Add-Problem $P 'E_SAFETY' ("instrument output must come straight from a limiter such as 'clip~ -0.5 0.5' (numbers between -1 and 1). '" + $sid + "' feeds plugout~ directly")
                    }
                }
            }
        }
    }
    return @{ P = $P; Code = $code }
}

function Build-Bytes([byte[]]$Raw) {
    $norm = Normalize-Source $Raw
    if ($null -ne $norm.Code) {
        $P = New-Problems
        Add-Problem $P $norm.Code $norm.Msg
        return @{ P = $P; Data = $null }
    }
    $r = Check-Patcher $norm.Text
    if ($r.P.Count -gt 0) { return @{ P = $r.P; Data = $null } }
    return @{ P = $r.P; Data = (Wrap-Device $norm.Text $r.Code) }
}

function Verify-Amxd([byte[]]$Data) {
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
    $text = New-Object byte[] ($Data.Length - 34)
    [Array]::Copy($Data, 32, $text, 0, $Data.Length - 34)
    $r = Check-Patcher $text
    foreach ($item in $r.P) { [void]$P.Add($item) }
    if ($null -ne $r.Code -and $r.Code -cne $code) {
        Add-Problem $P 'E_TYPE' ("the header says '" + $code + "' but the patcher says '" + $r.Code + "'")
    }
    return ,$P
}

# ---------------------------------------------------------------- commands

function Show-Report([string]$Name, $P) {
    foreach ($item in $P) { Write-Host ('  ' + $item.Code + '  ' + $item.Msg) }
    if ($P.Count -gt 0) { Write-Host ('FAILED ' + $Name + ' (' + $P.Count + ' problem(s))') }
}

function Get-Sources {
    $list = New-Object System.Collections.ArrayList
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
    if ([IO.Path]::IsPathRooted($Path)) { return $Path }
    return [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $Path))
}

function Cmd-Build($Paths) {
    $failed = 0
    foreach ($src in $Paths) {
        $src = Full-Path $src
        $name = [IO.Path]::GetFileName($src)
        $r = Build-Bytes ([IO.File]::ReadAllBytes($src))
        if ($null -eq $r.Data) { Show-Report $name $r.P; $failed++; continue }
        $dest = Get-OutPath $src
        [IO.File]::WriteAllBytes($dest, $r.Data)
        $again = Verify-Amxd ([IO.File]::ReadAllBytes($dest))
        if ($again.Count -gt 0) { Show-Report ([IO.Path]::GetFileName($dest)) $again; $failed++; continue }
        Write-Host ('ok  ' + [IO.Path]::GetFileName($dest) + '  (' + $r.Data.Length + ' bytes)')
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
        if (-not (Test-Path -LiteralPath $dest) -or -not (Same-Bytes ([IO.File]::ReadAllBytes($dest)) $r.Data)) {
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
    $P = Verify-Amxd ([IO.File]::ReadAllBytes($Path))
    if ($P.Count -gt 0) { Show-Report ([IO.Path]::GetFileName($Path)) $P; return 1 }
    Write-Host ('ok  ' + [IO.Path]::GetFileName($Path))
    return 0
}

function Cmd-Test {
    $tests = Join-Path $Root 'tests'
    $cases = (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $tests 'cases.json')))).cases
    $failed = 0
    foreach ($case in $cases) {
        $path = Join-Path $tests $case.file
        $raw = [IO.File]::ReadAllBytes($path)
        $got = New-Object System.Collections.ArrayList
        if ($path.EndsWith('.amxd')) {
            foreach ($item in (Verify-Amxd $raw)) { [void]$got.Add($item.Code) }
        } else {
            foreach ($item in (Build-Bytes $raw).P) { [void]$got.Add($item.Code) }
        }
        if ($got -ccontains $case.expect) {
            Write-Host ('ok  ' + $case.file + '  caught ' + $case.expect)
        } else {
            Write-Host ('FAIL  ' + $case.file + '  expected ' + $case.expect + ', got ' + ($got -join ' '))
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
        Write-Host 'Use: build.ps1 | build.ps1 "devices\Name.json" | build.ps1 check | build.ps1 verify "file.amxd" | build.ps1 test'
    }
}
exit $status
