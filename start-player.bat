@echo off
setlocal

rem Author: Programmer Xiaojiu WeChat:YOUR_CONTACT TG:your_contact
rem Copyright: 2014-2026
rem Description: website development, scripts, reverse engineering, payment integration

set "PORT=40005"
set "ROOT=%~dp0"
set "PAGE=m3u8-player.html"
if not exist "%ROOT%%PAGE%" if exist "%ROOT%m3u8.html" set "PAGE=m3u8.html"
if not exist "%ROOT%%PAGE%" for %%F in ("%ROOT%*.html") do (
  set "PAGE=%%~nxF"
  goto :FOUND_HTML_PAGE
)
:FOUND_HTML_PAGE
set "URL=http://127.0.0.1:%PORT%/%PAGE%"
set "PLAYER_PORT=%PORT%"
set "PLAYER_ROOT=%ROOT%"
set "PLAYER_PAGE=%PAGE%"
set "SERVER_PS1=%TEMP%\m3u8-player-server-%RANDOM%.ps1"

echo.
echo M3U8 preload player local server
echo ------------------------------------------------------------
echo Root: %ROOT%
echo URL : %URL%
echo.
echo Keep this window open. Close it to stop the local server.
echo No PHP, Python, or Node.js is required.
echo ------------------------------------------------------------
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$path = '%~f0'; $marker = ':POWERSHELL_START'; $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8); $pos = $text.LastIndexOf($marker); if ($pos -lt 0) { throw 'PowerShell marker not found.' }; $script = $text.Substring($pos + $marker.Length).TrimStart(); [IO.File]::WriteAllText('%SERVER_PS1%', $script, [Text.UTF8Encoding]::new($false))"
if errorlevel 1 (
  echo Failed to prepare local server script.
  pause
  exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%SERVER_PS1%"

del "%SERVER_PS1%" >nul 2>nul
endlocal
exit /b

:POWERSHELL_START
$ErrorActionPreference = "Stop"
$port = [int]$env:PLAYER_PORT
$root = (Resolve-Path -LiteralPath $env:PLAYER_ROOT).Path
$page = $env:PLAYER_PAGE
$url = "http://127.0.0.1:$port/$page"
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $port)

function Get-ContentType([string]$path) {
  switch -Regex ($path) {
    "\.html?$" { return "text/html; charset=utf-8" }
    "\.css$" { return "text/css; charset=utf-8" }
    "\.js$" { return "application/javascript; charset=utf-8" }
    "\.json$" { return "application/json; charset=utf-8" }
    "\.m3u8$" { return "application/vnd.apple.mpegurl; charset=utf-8" }
    "\.ts$" { return "video/mp2t" }
    "\.m4s$" { return "video/iso.segment" }
    "\.mp4$" { return "video/mp4" }
    default { return "application/octet-stream" }
  }
}

function Send-Response($stream, [int]$statusCode, [string]$statusText, [string]$contentType, [byte[]]$body) {
  $header = "HTTP/1.1 $statusCode $statusText`r`nContent-Type: $contentType`r`nContent-Length: $($body.Length)`r`nCache-Control: no-cache`r`nConnection: close`r`n`r`n"
  $headerBytes = [Text.Encoding]::ASCII.GetBytes($header)
  $stream.Write($headerBytes, 0, $headerBytes.Length)
  $stream.Write($body, 0, $body.Length)
}

try {
  $listener.Start()
} catch {
  Write-Host ""
  Write-Host "Port $port failed to start. It may already be in use."
  Read-Host "Press Enter to exit"
  exit 1
}

Write-Host "Local server started: http://127.0.0.1:$port/"
Write-Host "Opening: $url"
Write-Host "Keep this window open. Press Ctrl + C to stop."
Start-Process $url

while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $stream = $client.GetStream()
    $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::ASCII, $false, 1024, $true)
    $requestLine = $reader.ReadLine()
    if ([string]::IsNullOrWhiteSpace($requestLine)) {
      $client.Close()
      continue
    }

    do {
      $line = $reader.ReadLine()
    } while ($line)

    $parts = $requestLine.Split(" ")
    $rawPath = if ($parts.Length -ge 2) { $parts[1] } else { "/" }
    $pathOnly = ($rawPath -split "\?", 2)[0].TrimStart("/")
    $requestPath = [Uri]::UnescapeDataString($pathOnly)
    if ([string]::IsNullOrWhiteSpace($requestPath)) {
      $requestPath = $page
    }

    $requestPath = $requestPath -replace "/", [IO.Path]::DirectorySeparatorChar
    $fullPath = [IO.Path]::GetFullPath([IO.Path]::Combine($root, $requestPath))

    if (-not $fullPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
      Send-Response $stream 403 "Forbidden" "text/plain; charset=utf-8" ([Text.Encoding]::UTF8.GetBytes("403 Forbidden"))
    } elseif (-not [IO.File]::Exists($fullPath)) {
      Send-Response $stream 404 "Not Found" "text/plain; charset=utf-8" ([Text.Encoding]::UTF8.GetBytes("404 Not Found"))
    } else {
      Send-Response $stream 200 "OK" (Get-ContentType $fullPath) ([IO.File]::ReadAllBytes($fullPath))
    }
  } finally {
    $client.Close()
  }
}

