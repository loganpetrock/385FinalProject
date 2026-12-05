param(
    [Parameter(Mandatory = $true)]
    [string]$CoePath,

    [Parameter(Mandatory = $true)]
    [string]$MemPath
)

$raw = Get-Content -Raw -LiteralPath $CoePath
$match = [regex]::Match(
    $raw,
    'memory_initialization_vector\s*=\s*(?<bytes>[\s\S]*?);',
    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
)

if (-not $match.Success) {
    throw "Could not find memory_initialization_vector in $CoePath"
}

$bytes = @(
    $match.Groups['bytes'].Value.Split(',') |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -ne '' }
)

if ($bytes.Count -lt 1 -or $bytes.Count -gt 32768) {
    throw "Expected 1 to 32768 ROM bytes, found $($bytes.Count)"
}

foreach ($byte in $bytes) {
    if ($byte -notmatch '^[0-9A-Fa-f]{2}$') {
        throw "Invalid COE byte '$byte'"
    }
}

[System.IO.File]::WriteAllLines($MemPath, $bytes)
Write-Output "Converted $($bytes.Count) COE bytes to $MemPath"
