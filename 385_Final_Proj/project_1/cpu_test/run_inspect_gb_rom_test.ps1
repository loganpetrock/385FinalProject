$ErrorActionPreference = 'Stop'

$fixturePath = Join-Path ([System.IO.Path]::GetTempPath()) `
    ('gb-header-test-{0}.gbc' -f [guid]::NewGuid().ToString('N'))

try {
    $rom = [byte[]]::new(32768)
    $logo = [byte[]]@(
        0xCE,0xED,0x66,0x66,0xCC,0x0D,0x00,0x0B,0x03,0x73,0x00,0x83,
        0x00,0x0C,0x00,0x0D,0x00,0x08,0x11,0x1F,0x88,0x89,0x00,0x0E,
        0xDC,0xCC,0x6E,0xE6,0xDD,0xDD,0xD9,0x99,0xBB,0xBB,0x67,0x63,
        0x6E,0x0E,0xEC,0xCC,0xDD,0xDC,0x99,0x9F,0xBB,0xB9,0x33,0x3E
    )
    [Array]::Copy($logo, 0, $rom, 0x104, $logo.Length)
    $title = [System.Text.Encoding]::ASCII.GetBytes('TESTCGB')
    [Array]::Copy($title, 0, $rom, 0x134, $title.Length)
    $rom[0x143] = 0xC0
    $rom[0x146] = 0x00
    $rom[0x147] = 0x00
    $rom[0x148] = 0x00
    $rom[0x149] = 0x00

    $checksum = 0
    for ($index = 0x134; $index -le 0x14C; $index++) {
        $checksum = ($checksum - [int]$rom[$index] - 1) -band 0xFF
    }
    $rom[0x14D] = [byte]$checksum
    [System.IO.File]::WriteAllBytes($fixturePath, $rom)

    $report = (& (Join-Path $PSScriptRoot 'inspect_gb_rom.ps1') `
        -RomPath $fixturePath -AsJson) | ConvertFrom-Json

    if ($report.Title -ne 'TESTCGB') { throw "Unexpected title: $($report.Title)" }
    if ($report.CGBMode -ne 'CGB required') { throw "Unexpected CGB mode: $($report.CGBMode)" }
    if ($report.CartridgeType -ne '0x00 (ROM ONLY)') { throw "Unexpected mapper: $($report.CartridgeType)" }
    if ($report.DeclaredROMBytes -ne 32768) { throw 'Unexpected declared ROM size' }
    if (-not $report.NintendoLogoValid) { throw 'Nintendo logo validation failed' }
    if (-not $report.HeaderChecksumValid) { throw 'Header checksum validation failed' }
    if (-not $report.FileMatchesDeclaredROMSize) { throw 'ROM size validation failed' }
    if ($report.CurrentHardware -ne 'Not yet runnable as a standard cartridge image') {
        throw 'Compatibility status did not protect against a premature run attempt'
    }

    Write-Output 'PASS: Game Boy cartridge header inspector'
} finally {
    if (Test-Path -LiteralPath $fixturePath) {
        Remove-Item -LiteralPath $fixturePath -Force
    }
}
