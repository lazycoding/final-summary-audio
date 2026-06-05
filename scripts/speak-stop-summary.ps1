[CmdletBinding()]
param(
    [string]$Text,
    [int]$MaxChars = 260,
    [int]$Rate = 0,
    [int]$Volume = 100,
    [switch]$NoSpeak,
    [switch]$NoJson
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Write-HookResult {
    if (-not $NoJson) {
        [Console]::Out.Write("{}")
    }
}

function Get-JsonPropertyValue {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string[]]$Names
    )

    foreach ($name in $Names) {
        $property = $Object.PSObject.Properties[$name]
        if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
            return [string]$property.Value
        }
    }

    return ""
}

function Find-JsonPropertyValue {
    param(
        [Parameter(Mandatory = $true)]$Object,
        [Parameter(Mandatory = $true)][string[]]$Names,
        [int]$Depth = 0
    )

    if ($Depth -gt 6 -or $null -eq $Object -or $Object -is [string]) {
        return ""
    }

    $direct = Get-JsonPropertyValue -Object $Object -Names $Names
    if (-not [string]::IsNullOrWhiteSpace($direct)) {
        return $direct
    }

    if ($Object -is [System.Collections.IEnumerable]) {
        foreach ($item in $Object) {
            $found = Find-JsonPropertyValue -Object $item -Names $Names -Depth ($Depth + 1)
            if (-not [string]::IsNullOrWhiteSpace($found)) {
                return $found
            }
        }
        return ""
    }

    foreach ($property in $Object.PSObject.Properties) {
        $found = Find-JsonPropertyValue -Object $property.Value -Names $Names -Depth ($Depth + 1)
        if (-not [string]::IsNullOrWhiteSpace($found)) {
            return $found
        }
    }

    return ""
}

function Get-InputText {
    if (-not [string]::IsNullOrWhiteSpace($Text)) {
        return $Text
    }

    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return ""
    }

    try {
        $payload = $raw | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        return ""
    }

    return Find-JsonPropertyValue -Object $payload -Names @(
        "last_assistant_message",
        "last-assistant-message",
        "lastAssistantMessage",
        "assistant_message",
        "assistantMessage",
        "final_response",
        "finalResponse",
        "last_response",
        "lastResponse",
        "response",
        "message",
        "text"
    )
}

function New-TextToken {
    param([Parameter(Mandatory = $true)][int[]]$CodePoints)

    $chars = foreach ($codePoint in $CodePoints) {
        [char]$codePoint
    }
    return -join $chars
}

function Test-ShouldSpeak {
    param([Parameter(Mandatory = $true)][string]$Value)

    $mode = $env:CODEX_SUMMARY_AUDIO_MODE
    if ([string]::IsNullOrWhiteSpace($mode)) {
        $mode = "completion"
    }
    $mode = $mode.ToLowerInvariant()

    if ($mode -eq "always") {
        return $true
    }
    if ($mode -eq "marker") {
        return $Value -match '<!--\s*codex-summary-audio\s*-->'
    }
    if ($mode -eq "completion") {
        if ($Value -match '<!--\s*codex-summary-audio\s*-->') {
            return $true
        }
        if ($Value -match '(?i)\b(completed|done|implemented|fixed|verified|verification|created|installed|updated|summary|finished|passed|failed|blocked|unable)\b') {
            return $true
        }

        $zhTokens = @(
            (New-TextToken @(0x5DF2, 0x5B8C, 0x6210)),
            (New-TextToken @(0x5B8C, 0x6210)),
            (New-TextToken @(0x4FEE, 0x590D)),
            (New-TextToken @(0x9A8C, 0x8BC1)),
            (New-TextToken @(0x901A, 0x8FC7)),
            (New-TextToken @(0x5931, 0x8D25)),
            (New-TextToken @(0x963B, 0x585E)),
            (New-TextToken @(0x5DF2, 0x521B, 0x5EFA)),
            (New-TextToken @(0x5DF2, 0x5B89, 0x88C5)),
            (New-TextToken @(0x5DF2, 0x66F4, 0x65B0)),
            (New-TextToken @(0x603B, 0x7ED3))
        )
        foreach ($token in $zhTokens) {
            if ($Value.Contains($token)) {
                return $true
            }
        }
    }

    return $false
}

function ConvertTo-SpeechText {
    param(
        [Parameter(Mandatory = $true)][string]$Value,
        [Parameter(Mandatory = $true)][int]$Limit
    )

    $clean = $Value
    $clean = [regex]::Replace($clean, '(?is)<oai-mem-citation>.*?</oai-mem-citation>', ' ')
    $clean = [regex]::Replace($clean, '(?is)```.*?```', ' ')
    $clean = [regex]::Replace($clean, '(?is)<!--.*?-->', ' ')
    $clean = [regex]::Replace($clean, '(?m)^::[a-zA-Z-]+\{.*?\}\s*$', ' ')
    $clean = [regex]::Replace($clean, '\[([^\]]+)\]\([^)]+\)', '$1')
    $clean = [regex]::Replace($clean, 'https?://\S+', ' ')
    $clean = $clean -replace "[`*_>#]+", " "
    $clean = [regex]::Replace($clean, '(?m)^\s*[-+]\s+', '')
    $clean = [regex]::Replace($clean, '\s+', ' ').Trim()

    if ([string]::IsNullOrWhiteSpace($clean)) {
        return ""
    }

    if ($Limit -le 0 -or $clean.Length -le $Limit) {
        return $clean
    }

    $prefix = $clean.Substring(0, [Math]::Min($Limit, $clean.Length))
    $sentenceEnd = $prefix.LastIndexOfAny(@([char]0x3002, [char]0xFF01, [char]0xFF1F, [char]".", [char]"!", [char]"?"))
    if ($sentenceEnd -gt 80) {
        $prefix = $prefix.Substring(0, $sentenceEnd + 1)
    }
    else {
        $lastSpace = $prefix.LastIndexOf(" ")
        if ($lastSpace -gt 80) {
            $prefix = $prefix.Substring(0, $lastSpace)
        }
    }

    return ($prefix.Trim() + " Summary truncated.")
}

function Clamp-Int {
    param(
        [Parameter(Mandatory = $true)][int]$Value,
        [Parameter(Mandatory = $true)][int]$Min,
        [Parameter(Mandatory = $true)][int]$Max
    )

    return [Math]::Min($Max, [Math]::Max($Min, $Value))
}

try {
    if ($env:CODEX_SUMMARY_AUDIO -eq "0") {
        Write-HookResult
        exit 0
    }

    if ($env:CODEX_SUMMARY_AUDIO_MAX_CHARS -match "^\d+$") {
        $MaxChars = [int]$env:CODEX_SUMMARY_AUDIO_MAX_CHARS
    }
    if ($env:CODEX_SUMMARY_AUDIO_RATE -match "^-?\d+$") {
        $Rate = [int]$env:CODEX_SUMMARY_AUDIO_RATE
    }
    if ($env:CODEX_SUMMARY_AUDIO_VOLUME -match "^\d+$") {
        $Volume = [int]$env:CODEX_SUMMARY_AUDIO_VOLUME
    }

    $sourceText = Get-InputText
    if ([string]::IsNullOrWhiteSpace($sourceText) -or -not (Test-ShouldSpeak -Value $sourceText)) {
        Write-HookResult
        exit 0
    }

    $speechText = ConvertTo-SpeechText -Value $sourceText -Limit $MaxChars
    if ([string]::IsNullOrWhiteSpace($speechText)) {
        Write-HookResult
        exit 0
    }

    if (-not $NoSpeak) {
        Add-Type -AssemblyName System.Speech
        $synth = [System.Speech.Synthesis.SpeechSynthesizer]::new()
        try {
            $synth.SetOutputToDefaultAudioDevice()
            $synth.Rate = Clamp-Int -Value $Rate -Min -10 -Max 10
            $synth.Volume = Clamp-Int -Value $Volume -Min 0 -Max 100

            $hasCjk = $speechText -match "[\u4e00-\u9fff]"
            if ($hasCjk) {
                $zhVoice = $synth.GetInstalledVoices() |
                    Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -like "zh-*" } |
                    Select-Object -First 1
                if ($null -ne $zhVoice) {
                    $synth.SelectVoice($zhVoice.VoiceInfo.Name)
                }
            }

            $synth.Speak($speechText)
        }
        finally {
            if ($null -ne $synth) {
                $synth.Dispose()
            }
        }
    }

    Write-HookResult
    exit 0
}
catch {
    Write-HookResult
    exit 0
}
