param(
    [string]$OutputPath = (Join-Path $PSScriptRoot 'target_chase.gb')
)

$bytes = [System.Collections.Generic.List[byte]]::new()
$labels = @{}
$fixups = [System.Collections.Generic.List[object]]::new()

function Emit([int[]]$Values) {
    foreach ($value in $Values) {
        if ($value -lt 0 -or $value -gt 255) { throw "Invalid byte $value" }
        $bytes.Add([byte]$value)
    }
}

function Mark([string]$Name) {
    if ($labels.ContainsKey($Name)) { throw "Duplicate label $Name" }
    $labels[$Name] = $bytes.Count
}

function Emit-Jr([int]$Opcode, [string]$Target) {
    Emit @($Opcode, 0)
    $fixups.Add([pscustomobject]@{ Kind='JR'; Position=$bytes.Count-1; Target=$Target })
}

function Emit-Jp([string]$Target) {
    Emit @(0xC3, 0, 0)
    $fixups.Add([pscustomobject]@{ Kind='JP'; Position=$bytes.Count-2; Target=$Target })
}

# Tile 1: solid red player (low plane FF, high plane 00).
Emit @(0x21,0x10,0x80, 0x06,0x08)                 # LD HL,$8010; LD B,8
Mark 'player_tile'
Emit @(0x3E,0xFF, 0x22, 0xAF, 0x22, 0x05)       # two bytes per row
Emit-Jr 0x20 'player_tile'                        # JR NZ

# Tile 2: solid green target (low plane 00, high plane FF).
Emit @(0x21,0x20,0x80, 0x06,0x08)                 # LD HL,$8020; LD B,8
Mark 'target_tile'
Emit @(0xAF, 0x22, 0x3E,0xFF, 0x22, 0x05)
Emit-Jr 0x20 'target_tile'

# Clear the visible 18 rows of the 32-byte-wide background map.
Emit @(0x21,0x00,0x98, 0x06,0x12)                 # LD HL,$9800; LD B,18
Mark 'clear_row'
Emit @(0x0E,0x20, 0xAF)                           # LD C,32; XOR A
Mark 'clear_column'
Emit @(0x22, 0x0D)                                # LD (HL+),A; DEC C
Emit-Jr 0x20 'clear_column'
Emit @(0x05)                                      # DEC B
Emit-Jr 0x20 'clear_row'

# Player starts near the center. The green target starts upper-left.
Emit @(0x21,0x2A,0x99, 0x3E,0x01, 0x77)           # HL=$992A; (HL)=1
Emit @(0x11,0xA5,0x98, 0x3E,0x02, 0x12)           # DE=$98A5; (DE)=2
Emit @(0x06,0x00)                                 # B toggles target position

Mark 'main_loop'
Emit @(0x3E,0x20, 0xEA,0x00,0xFF, 0xFA,0x00,0xFF)# select/read directions
Emit @(0xCB,0x47); Emit-Jr 0x28 'move_right'       # BIT 0,A; JR Z
Emit @(0xCB,0x4F); Emit-Jr 0x28 'move_left'        # BIT 1,A; JR Z
Emit @(0xCB,0x57); Emit-Jr 0x28 'move_up'          # BIT 2,A; JR Z
Emit @(0xCB,0x5F); Emit-Jr 0x28 'move_down'        # BIT 3,A; JR Z
Emit-Jp 'main_loop'

Mark 'move_right'
Emit @(0x7D, 0xE6,0x1F, 0xFE,0x13)                # A=L&31; compare column 19
Emit-Jr 0x28 'wait_release'
Emit @(0xAF,0x77, 0x23)                            # erase; INC HL
Emit-Jp 'player_moved'

Mark 'move_left'
Emit @(0x7D, 0xE6,0x1F, 0xFE,0x00)                # compare column 0
Emit-Jr 0x28 'wait_release'
Emit @(0xAF,0x77, 0x2B)                            # erase; DEC HL
Emit-Jp 'player_moved'

Mark 'move_up'
Emit @(0x7C, 0xFE,0x98)                            # top row is $9800-$981F
Emit-Jr 0x20 'move_up_allowed'
Emit @(0x7D, 0xFE,0x20)
Emit-Jr 0x38 'wait_release'                        # JR C
Mark 'move_up_allowed'
Emit @(0xAF,0x77, 0x7D, 0xD6,0x20, 0x6F)          # erase; L-=32
Emit-Jr 0x30 'move_up_no_borrow'                   # JR NC
Emit @(0x25)                                      # DEC H
Mark 'move_up_no_borrow'
Emit-Jp 'player_moved'

Mark 'move_down'
Emit @(0x7C, 0xFE,0x9A)                            # last row starts at $9A20
Emit-Jr 0x20 'move_down_allowed'
Emit @(0x7D, 0xFE,0x20)
Emit-Jr 0x30 'wait_release'                        # JR NC
Mark 'move_down_allowed'
Emit @(0xAF,0x77, 0x7D, 0xC6,0x20, 0x6F)          # erase; L+=32
Emit-Jr 0x30 'move_down_no_carry'                  # JR NC
Emit @(0x24)                                      # INC H
Mark 'move_down_no_carry'
Emit-Jp 'player_moved'

Mark 'player_moved'
Emit @(0x3E,0x01, 0x77)                            # draw player
Emit @(0x7C,0xBA); Emit-Jr 0x20 'wait_release'     # H == D?
Emit @(0x7D,0xBB); Emit-Jr 0x20 'wait_release'     # L == E?

# Collected: alternate the target between upper-left and lower-right.
Emit @(0x78, 0xEE,0x01, 0x47, 0xFE,0x00)          # A=B^1; B=A
Emit-Jr 0x28 'goal_upper_left'
Emit @(0x11,0x32,0x9A)                            # DE=$9A32
Emit-Jp 'place_goal'
Mark 'goal_upper_left'
Emit @(0x11,0xA5,0x98)                            # DE=$98A5
Mark 'place_goal'
Emit @(0x3E,0x02, 0x12)                            # (DE)=2
Emit-Jp 'wait_release'

# One move per key press.
Mark 'wait_release'
Emit @(0x3E,0x20, 0xEA,0x00,0xFF, 0xFA,0x00,0xFF)
Emit @(0xE6,0x0F, 0xFE,0x0F)
Emit-Jr 0x20 'wait_release'
Emit-Jp 'main_loop'

foreach ($fixup in $fixups) {
    if (-not $labels.ContainsKey($fixup.Target)) {
        throw "Undefined label $($fixup.Target)"
    }
    $target = [int]$labels[$fixup.Target]
    if ($fixup.Kind -eq 'JR') {
        $offset = $target - ($fixup.Position + 1)
        if ($offset -lt -128 -or $offset -gt 127) {
            throw "JR to $($fixup.Target) is out of range: $offset"
        }
        $bytes[$fixup.Position] = [byte]($offset -band 0xFF)
    } else {
        $bytes[$fixup.Position] = [byte]($target -band 0xFF)
        $bytes[$fixup.Position + 1] = [byte](($target -shr 8) -band 0xFF)
    }
}

if ($bytes.Count -gt 256) {
    throw "Target Chase ROM exceeds the current 256-byte Test_ROM: $($bytes.Count) bytes"
}

$outputDirectory = Split-Path -Parent $OutputPath
if ($outputDirectory) { New-Item -ItemType Directory -Force $outputDirectory | Out-Null }
[System.IO.File]::WriteAllBytes($OutputPath, $bytes.ToArray())
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $OutputPath).Hash
Write-Output "Built Target Chase: $($bytes.Count) bytes"
Write-Output "ROM: $OutputPath"
Write-Output "SHA-256: $hash"
