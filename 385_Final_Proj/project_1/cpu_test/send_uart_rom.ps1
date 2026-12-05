param(
    [Parameter(Mandatory = $true)]
    [string]$RomPath,

    [Parameter(Mandatory = $true)]
    [string]$Port,

    [int]$Baud = 1000000,
    [int]$HeaderPauseMs = 250
)

$resolvedRom = (Resolve-Path -LiteralPath $RomPath).Path
$rom = [System.IO.File]::ReadAllBytes($resolvedRom)
if ($rom.Length -lt 1 -or $rom.Length -gt 8388608) {
    throw "ROM must contain between 1 byte and 8 MiB; found $($rom.Length)"
}

$header = [byte[]]::new(8)
$header[0] = [byte][char]'G'
$header[1] = [byte][char]'B'
$header[2] = [byte][char]'R'
$header[3] = [byte][char]'M'
[Array]::Copy([BitConverter]::GetBytes([uint32]$rom.Length), 0, $header, 4, 4)

$serial = [System.IO.Ports.SerialPort]::new($Port, $Baud, 'None', 8, 'One')
$serial.Handshake = 'None'
$serial.WriteTimeout = 10000
try {
    $serial.Open()
    $serial.Write($header, 0, $header.Length)
    Start-Sleep -Milliseconds $HeaderPauseMs

    $chunkBytes = 4096
    $started = Get-Date
    for ($offset = 0; $offset -lt $rom.Length; $offset += $chunkBytes) {
        $count = [Math]::Min($chunkBytes, $rom.Length - $offset)
        $serial.Write($rom, $offset, $count)
        if (($offset % (256 * 1024)) -eq 0) {
            $percent = [Math]::Floor(100 * $offset / $rom.Length)
            Write-Progress -Activity 'Sending ROM to FPGA' -PercentComplete $percent
        }
    }
    $serial.BaseStream.Flush()
    Write-Progress -Activity 'Sending ROM to FPGA' -Completed
    $elapsed = (Get-Date) - $started
    Write-Output ("Sent {0} bytes from {1} to {2} at {3} baud in {4:N1} s" -f `
        $rom.Length, $resolvedRom, $Port, $Baud, $elapsed.TotalSeconds)
} finally {
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
}
