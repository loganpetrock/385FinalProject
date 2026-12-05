param(
    [Parameter(Mandatory = $true)]
    [string]$RomPath,

    [switch]$AsJson
)

$resolvedRom = (Resolve-Path -LiteralPath $RomPath).Path
$rom = [System.IO.File]::ReadAllBytes($resolvedRom)
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $resolvedRom).Hash

function Write-Report([object]$Report) {
    if ($AsJson) {
        $Report | ConvertTo-Json -Depth 4
    } else {
        $Report | Format-List
    }
}

if ($rom.Length -lt 0x150) {
    Write-Report ([pscustomobject][ordered]@{
        Path = $resolvedRom
        Bytes = $rom.Length
        SHA256 = $hash
        ImageKind = 'Headerless/custom flat binary'
        InstallerCapacity = if ($rom.Length -le 32768) { 'Fits current 32 KiB loader' } else { 'Too large' }
        CurrentHardware = 'Custom ROM only; compatibility depends on implemented CPU/PPU/I/O behavior'
    })
    exit 0
}

$cartridgeTypes = @{
    0x00 = 'ROM ONLY'; 0x01 = 'MBC1'; 0x02 = 'MBC1+RAM';
    0x03 = 'MBC1+RAM+BATTERY'; 0x05 = 'MBC2'; 0x06 = 'MBC2+BATTERY';
    0x08 = 'ROM+RAM'; 0x09 = 'ROM+RAM+BATTERY'; 0x0F = 'MBC3+TIMER+BATTERY';
    0x10 = 'MBC3+TIMER+RAM+BATTERY'; 0x11 = 'MBC3'; 0x12 = 'MBC3+RAM';
    0x13 = 'MBC3+RAM+BATTERY'; 0x19 = 'MBC5'; 0x1A = 'MBC5+RAM';
    0x1B = 'MBC5+RAM+BATTERY'; 0x1C = 'MBC5+RUMBLE';
    0x1D = 'MBC5+RUMBLE+RAM'; 0x1E = 'MBC5+RUMBLE+RAM+BATTERY'
}
$romSizes = @{
    0x00 = 32768; 0x01 = 65536; 0x02 = 131072; 0x03 = 262144;
    0x04 = 524288; 0x05 = 1048576; 0x06 = 2097152; 0x07 = 4194304;
    0x08 = 8388608; 0x52 = 1179648; 0x53 = 1310720; 0x54 = 1572864
}
$ramSizes = @{
    0x00 = 0; 0x01 = 2048; 0x02 = 8192; 0x03 = 32768;
    0x04 = 131072; 0x05 = 65536
}

$cgbFlag = [int]$rom[0x143]
$titleEnd = if ($cgbFlag -eq 0x80 -or $cgbFlag -eq 0xC0) { 0x142 } else { 0x143 }
$titleBytes = $rom[0x134..$titleEnd]
$title = [System.Text.Encoding]::ASCII.GetString($titleBytes).Trim([char]0, ' ')

$logoExpected = [byte[]]@(
    0xCE,0xED,0x66,0x66,0xCC,0x0D,0x00,0x0B,0x03,0x73,0x00,0x83,
    0x00,0x0C,0x00,0x0D,0x00,0x08,0x11,0x1F,0x88,0x89,0x00,0x0E,
    0xDC,0xCC,0x6E,0xE6,0xDD,0xDD,0xD9,0x99,0xBB,0xBB,0x67,0x63,
    0x6E,0x0E,0xEC,0xCC,0xDD,0xDC,0x99,0x9F,0xBB,0xB9,0x33,0x3E
)
$logoValid = $true
for ($index = 0; $index -lt $logoExpected.Length; $index++) {
    if ($rom[0x104 + $index] -ne $logoExpected[$index]) {
        $logoValid = $false
        break
    }
}

$checksum = 0
for ($index = 0x134; $index -le 0x14C; $index++) {
    $checksum = ($checksum - [int]$rom[$index] - 1) -band 0xFF
}
$headerChecksumValid = ($checksum -eq [int]$rom[0x14D])

$cartridgeCode = [int]$rom[0x147]
$romSizeCode = [int]$rom[0x148]
$ramSizeCode = [int]$rom[0x149]
$cartridgeType = if ($cartridgeTypes.ContainsKey($cartridgeCode)) {
    $cartridgeTypes[$cartridgeCode]
} else {
    'Unknown/unlisted'
}
$declaredRomBytes = if ($romSizes.ContainsKey($romSizeCode)) { $romSizes[$romSizeCode] } else { $null }
$declaredRamBytes = if ($ramSizes.ContainsKey($ramSizeCode)) { $ramSizes[$ramSizeCode] } else { $null }
$cgbMode = switch ($cgbFlag) {
    0x80 { 'Supports CGB and DMG' }
    0xC0 { 'CGB required' }
    default { 'DMG/monochrome' }
}

$blockers = [System.Collections.Generic.List[string]]::new()
if ($rom.Length -gt 32768) {
    $blockers.Add('Image exceeds the current 32 KiB PC installer/source limit.')
}
if ($cartridgeCode -ne 0x00) {
    $blockers.Add("Mapper $cartridgeType is not implemented; CPU addresses are currently passed through unchanged.")
}
if ($cgbFlag -eq 0x80 -or $cgbFlag -eq 0xC0) {
    $blockers.Add('CGB banking, palette, DMA, speed-switch, and full LCD behavior are not implemented.')
}
$blockers.Add('Standard boot/post-boot state, CPU timing, interrupts, timers, and full PPU behavior still need compatibility work.')

Write-Report ([pscustomobject][ordered]@{
    Path = $resolvedRom
    Bytes = $rom.Length
    SHA256 = $hash
    ImageKind = 'Game Boy cartridge image'
    Title = $title
    CGBMode = $cgbMode
    CartridgeType = ('0x{0:X2} ({1})' -f $cartridgeCode, $cartridgeType)
    DeclaredROMBytes = $declaredRomBytes
    DeclaredRAMBytes = $declaredRamBytes
    SGBSupport = ([int]$rom[0x146] -eq 0x03)
    NintendoLogoValid = $logoValid
    HeaderChecksumValid = $headerChecksumValid
    FileMatchesDeclaredROMSize = ($null -ne $declaredRomBytes -and $rom.Length -eq $declaredRomBytes)
    InstallerCapacity = if ($rom.Length -le 32768) { 'Fits current 32 KiB loader' } else { 'Too large for current loader' }
    CurrentHardware = 'Not yet runnable as a standard cartridge image'
    Blockers = $blockers.ToArray()
})
