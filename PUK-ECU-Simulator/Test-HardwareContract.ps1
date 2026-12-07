# Discrete reference for replay queue semantics. Ticks are synthetic units.
$ErrorActionPreference = 'Stop'

function Invoke-ReplayFixture {
    param([hashtable[]] $Steps)

    $activeEpoch = 1
    $validUntil = -1
    $queue = @()
    $failed = $false
    $records = [System.Collections.Generic.List[string]]::new()

    for ($tick = 0; $tick -lt $Steps.Length; $tick++) {
        $step = $Steps[$tick]
        if ($step.ContainsKey('NewEpoch')) {
            $activeEpoch++
            $validUntil = $tick - 1
            $queue = @()
            $records.Add("${tick}:epoch:$activeEpoch")
        }

        if ($step.ContainsKey('Commit') -and -not $failed) {
            $commit = $step.Commit
            if ($commit.Epoch -ne $activeEpoch) {
                $records.Add("${tick}:stale:$($commit.Epoch)")
            } else {
                if ($commit.CoveredUntil -lt [Math]::Max($validUntil, $tick)) {
                    throw 'Commit cannot shorten coverage or end in the past.'
                }
                foreach ($event in $commit.Events) {
                    if ($event.Tick -le $validUntil -or $event.Tick -lt $tick -or $event.Tick -gt $commit.CoveredUntil) {
                        throw 'Event must be inside the newly committed interval.'
                    }
                }
                $queue += $commit.Events
                $validUntil = $commit.CoveredUntil
            }
        }

        if (-not $failed -and $tick -gt $validUntil) {
            $failed = $true
            $records.Add("${tick}:fail-closed")
        }

        if (-not $failed) {
            foreach ($event in $queue) {
                if ($event.Tick -eq $tick) {
                    $records.Add("${tick}:edge:$($event.Name)")
                }
            }
            $queue = @($queue.Where({ $_.Tick -gt $tick }))
        }
    }
    return $records.ToArray()
}

function Test-Fixture {
    param([string] $Name, [hashtable[]] $Steps, [string[]] $Expected)
    $actual = (Invoke-ReplayFixture $Steps) -join '|'
    if ($actual -cne ($Expected -join '|')) {
        throw "$Name produced $actual"
    }
    Write-Output "PASS $Name"
}

Test-Fixture 'host stall does not empty valid look-ahead early' @(
    @{ Commit = @{ Epoch = 1; CoveredUntil = 3; Events = @(@{ Tick = 2; Name = 'CKP' }) } },
    @{}, @{}, @{}, @{},
    @{ Commit = @{ Epoch = 1; CoveredUntil = 6; Events = @(@{ Tick = 5; Name = 'Late' }) } }
) @('2:edge:CKP', '4:fail-closed')

Test-Fixture 'input invalidates queued edge and stale host commit' @(
    @{ Commit = @{ Epoch = 1; CoveredUntil = 4; Events = @(@{ Tick = 3; Name = 'OldIGF' }) } },
    @{ NewEpoch = $true; Commit = @{ Epoch = 2; CoveredUntil = 4; Events = @(@{ Tick = 2; Name = 'NewIGF' }) } },
    @{ Commit = @{ Epoch = 1; CoveredUntil = 5; Events = @(@{ Tick = 4; Name = 'Stale' }) } },
    @{}, @{}, @{}
) @('1:epoch:2', '2:stale:1', '2:edge:NewIGF', '5:fail-closed')

Test-Fixture 'invalidation before replacement does not emit old edge' @(
    @{ Commit = @{ Epoch = 1; CoveredUntil = 3; Events = @(@{ Tick = 1; Name = 'OldCKP' }) } },
    @{ NewEpoch = $true },
    @{ Commit = @{ Epoch = 2; CoveredUntil = 3; Events = @(@{ Tick = 2; Name = 'Unarmed' }) } }
) @('1:epoch:2', '1:fail-closed')

Test-Fixture 'empty interval is valid and can be extended' @(
    @{ Commit = @{ Epoch = 1; CoveredUntil = 2; Events = @() } },
    @{},
    @{ Commit = @{ Epoch = 1; CoveredUntil = 3; Events = @(@{ Tick = 3; Name = 'CKP' }) } },
    @{}, @{}
) @('3:edge:CKP', '4:fail-closed')

# Model a compare register armed before invalidation, and a width deadline that
# must be enforced locally even when the upstream queue stops advancing.
function Invoke-OutputFixture {
    param([switch] $GateCompareAtOutput, [switch] $LocalPulseWidth)

    $activeEpoch = 1
    $compareRegister = @{ Tick = 3; Epoch = 1 }
    $pulseHigh = $false
    $pulseEnd = 6
    $records = [System.Collections.Generic.List[string]]::new()

    for ($tick = 0; $tick -le 9; $tick++) {
        # The destination receives the epoch update on the same tick as its
        # previously armed compare. Invalidation wins under the fixture contract.
        if ($tick -eq 3) { $activeEpoch++ }
        if ($tick -eq $compareRegister.Tick -and
            (-not $GateCompareAtOutput -or $compareRegister.Epoch -eq $activeEpoch)) {
            $records.Add("${tick}:stale-edge")
        }

        # An independent, valid pulse starts after invalidation. The upstream
        # FIFO cannot deliver any new events on ticks 5, 6, or 7.
        if ($tick -eq 4) {
            $pulseHigh = $true
            $records.Add("${tick}:rise")
        }
        $fifoStalled = $tick -ge 5 -and $tick -le 7
        if ($pulseHigh -and $tick -ge $pulseEnd -and ($LocalPulseWidth -or -not $fifoStalled)) {
            $pulseHigh = $false
            $records.Add("${tick}:fall")
        }
    }
    return $records.ToArray()
}

$unsafeOutput = (Invoke-OutputFixture) -join '|'
if ($unsafeOutput -cne '3:stale-edge|4:rise|8:fall') {
    throw "Unexpected unsafe output fixture: $unsafeOutput"
}
Write-Output 'PASS counterexample emits already-armed stale edge and stretches pulse'

$guardedOutput = (Invoke-OutputFixture -GateCompareAtOutput -LocalPulseWidth) -join '|'
if ($guardedOutput -cne '4:rise|6:fall') {
    throw "Unexpected guarded output fixture: $guardedOutput"
}
Write-Output 'PASS epoch check suppresses stale compare and local falling deadline preserves width'
