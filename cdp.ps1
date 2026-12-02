param(
    [string]$Mode = 'wait',
    [int]$Port = 9222,
    [string]$Chrome = '',
    [string]$Udd = '',
    [string]$ProfileDir = 'Default',
    [string]$Url = '',
    [string]$UrlMatch = '',
    [string]$Marker = '',
    [int]$Timeout = 30,
    [int]$MinLen = 40,
    [int]$Stable = 2,
    [int]$MinLines = 100,
    [int]$MinChars = 30000,
    [int]$X = 0, [int]$Y = 0, [int]$W = 1280, [int]$H = 720,
    [string]$PidFile = ''
)

$ErrorActionPreference = 'Stop'

$JS = @'
(function(){
  var d = document;
  var html = d.documentElement ? d.documentElement.outerHTML : '';
  var txt = d.body ? (d.body.innerText || '') : '';
  return JSON.stringify({
    lines: html.split('\n').length,
    chars: html.length,
    ready: d.readyState === 'complete',
    len: txt.trim().length,
    title: d.title || '',
    url: location.href
  });
})()
'@

function Get-BrowserWs([int]$p) {
    try { return (Invoke-RestMethod -Uri "http://127.0.0.1:$p/json/version" -TimeoutSec 3).webSocketDebuggerUrl } catch { return $null }
}

function Get-PageTarget([int]$p, [string]$match) {
    try {
        $list = Invoke-RestMethod -Uri "http://127.0.0.1:$p/json/list" -TimeoutSec 3
        $pages = @($list | Where-Object { $_.type -eq 'page' -and $_.webSocketDebuggerUrl })
        if ($match) {
            $f = @($pages | Where-Object { $_.url -like "*$match*" })
            if ($f.Count -gt 0) { return $f[0] }
            return $null
        }
        if ($pages.Count -gt 0) { return $pages[0] }
        return $null
    } catch { return $null }
}

function Invoke-Cdp([string]$wsUrl, [string]$method, [hashtable]$prms) {
    $cts = New-Object System.Threading.CancellationTokenSource
    $cts.CancelAfter(6000)
    $ws = New-Object System.Net.WebSockets.ClientWebSocket
    try {
        $ws.ConnectAsync([Uri]$wsUrl, $cts.Token).GetAwaiter().GetResult()
        $payload = @{ id = 1; method = $method; params = $prms } | ConvertTo-Json -Depth 12 -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
        $seg = New-Object 'System.ArraySegment[byte]' -ArgumentList (,$bytes)
        $ws.SendAsync($seg, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $cts.Token).GetAwaiter().GetResult()
        $buf = New-Object byte[] 1048576
        for ($i = 0; $i -lt 60; $i++) {
            $sb = New-Object System.Text.StringBuilder
            do {
                $seg2 = New-Object 'System.ArraySegment[byte]' -ArgumentList (,$buf)
                $res = $ws.ReceiveAsync($seg2, $cts.Token).GetAwaiter().GetResult()
                [void]$sb.Append([System.Text.Encoding]::UTF8.GetString($buf, 0, $res.Count))
            } while (-not $res.EndOfMessage)
            $obj = $sb.ToString() | ConvertFrom-Json
            if ($obj.id -eq 1) { return $obj }
        }
        return $null
    } finally {
        try { $ws.Dispose() } catch {}
        try { $cts.Dispose() } catch {}
    }
}

function Get-State([int]$p, [string]$match) {
    $t = Get-PageTarget $p $match
    if (-not $t) { return $null }
    try {
        $r = Invoke-Cdp $t.webSocketDebuggerUrl 'Runtime.evaluate' @{ expression = $JS; returnByValue = $true; awaitPromise = $true }
        if ($r -and $r.result -and $r.result.result -and $r.result.result.value) {
            return ($r.result.result.value | ConvertFrom-Json)
        }
    } catch {}
    return $null
}

if ($Mode -eq 'screen') {
    Add-Type -AssemblyName System.Windows.Forms
    $r = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    Write-Output ("{0} {1}" -f $r.Width, $r.Height)
    exit 0
}

if ($Mode -eq 'probe') {
    $o = Get-State $Port $UrlMatch
    if (-not $o) { Write-Host "net vkladki na porte $Port (match='$UrlMatch')"; exit 1 }
    Write-Host ("url        : " + $o.url)
    Write-Host ("title      : " + $o.title)
    Write-Host ("HTML lines : " + $o.lines)
    Write-Host ("HTML chars : " + $o.chars)
    Write-Host ("readyState : " + $o.ready)
    Write-Host ("text len   : " + $o.len)
    if ($o.lines -gt $MinLines) { Write-Host "RESULT: ZAGRUZENO" } else { Write-Host "RESULT: MALO STROK" }
    exit 0
}

if ($Mode -eq 'launch') {
    $a = @(
        "--user-data-dir=`"$Udd`"",
        "--profile-directory=$ProfileDir",
        "--remote-debugging-port=$Port",
        "--remote-allow-origins=*",
        "--no-first-run", "--no-default-browser-check", "--disable-session-crashed-bubble",
        "--new-window", "--window-position=$X,$Y", "--window-size=$W,$H",
        "`"$Url`""
    )
    $p = Start-Process -FilePath $Chrome -ArgumentList $a -PassThru
    if ($PidFile) { Set-Content -Path $PidFile -Value $p.Id -Encoding ASCII }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $Timeout) {
        if (Get-BrowserWs $Port) { Write-Host "    devtools port $Port up"; exit 0 }
        Start-Sleep -Milliseconds 300
    }
    Write-Host "    devtools port $Port NOT up"
    exit 1
}

if ($Mode -eq 'open') {
    $ws = Get-BrowserWs $Port
    if (-not $ws) { exit 1 }
    $r = Invoke-Cdp $ws 'Target.createTarget' @{ url = $Url }
    if ($r -and $r.result -and $r.result.targetId) { exit 0 }
    exit 1
}

if ($Mode -eq 'close') {
    $ws = Get-BrowserWs $Port
    if ($ws) { try { Invoke-Cdp $ws 'Browser.close' @{} | Out-Null } catch {} }
    Start-Sleep -Milliseconds 1200
    if ($PidFile -and (Test-Path $PidFile)) {
        $procId = 0
        try { $procId = [int](Get-Content $PidFile -First 1) } catch {}
        if ($procId -gt 0 -and (Get-Process -Id $procId -ErrorAction SilentlyContinue)) {
            & taskkill /F /T /PID $procId 2>$null | Out-Null
        }
    }
    exit 0
}

if ($Mode -eq 'wait') {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $Timeout) {
        $o = Get-State $Port $UrlMatch
        if ($o) {
            Write-Host ("    HTML lines={0} chars={1} readyState={2}" -f $o.lines, $o.chars, $o.ready)
            if ($o.lines -gt $MinLines) {
                Write-Host ("    READY: strok " + $o.lines + " > " + $MinLines + " | " + $o.title)
                exit 0
            }
            if ($MinChars -gt 0 -and $o.chars -ge $MinChars -and $o.ready) {
                Write-Host ("    READY: HTML sverty v 1 stroku, no " + $o.chars + " simvolov | " + $o.title)
                exit 0
            }
        }
        else {
            if ($Url) {
                try {
                    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 5
                    $lines = ($resp.Content -split "`n").Count
                    Write-Host "    CDP molchit, po HTTP lines=$lines"
                    if ($lines -gt $MinLines) { Write-Host "    READY (HTTP)"; exit 0 }
                } catch { Write-Host "    net vkladki i HTTP ne otvetil" }
            } else { Write-Host "    vkladka ne naydena" }
        }
        Start-Sleep -Milliseconds 700
    }
    Write-Host "    TIMEOUT: strok menshe $MinLines"
    exit 1
}

exit 1