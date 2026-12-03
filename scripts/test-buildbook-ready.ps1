function Get-BuildbookPort([string]$Root) {
  $config = Get-Content -LiteralPath (Join-Path $Root '.env') -Raw -Encoding UTF8
  $match = [regex]::Match($config, '(?m)^\s*BUILDBOOK_LOCAL_API_PORT\s*=\s*(\d{1,5})\s*(?:#.*)?$')
  if ($match.Success) {
    $value = [int]$match.Groups[1].Value
    if ($value -ge 1 -and $value -le 65535) { return $value }
    throw 'Некорректный порт локального API.'
  }
  return 43127
}

function Test-BuildbookReady([string]$Root, [int]$Port = 0) {
  $client = $null
  try {
    $config = Get-Content -LiteralPath (Join-Path $Root '.env') -Raw -Encoding UTF8
    $token = [regex]::Match($config, '(?m)^\s*BUILDBOOK_LOCAL_API_TOKEN\s*=\s*([^\r\n#]+)').Groups[1].Value.Trim().Trim('"', "'")
    if ($token.Length -lt 32) { return $false }
    if ($Port -eq 0) { $Port = Get-BuildbookPort $Root }
    $origin = 'http://127.0.0.1:' + $Port
    Add-Type -AssemblyName System.Net.Http
    $handler = New-Object Net.Http.HttpClientHandler
    $handler.UseProxy = $false
    $handler.AllowAutoRedirect = $false
    $client = [Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(2)
    $client.DefaultRequestHeaders.Add('Origin', $origin)
    $client.DefaultRequestHeaders.Authorization = [Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer', $token)
    $payload = [Net.Http.StringContent]::new('{}', [Text.Encoding]::UTF8, 'application/json')
    $bootstrap = $client.PostAsync($origin + '/api/session/bootstrap', $payload).GetAwaiter().GetResult()
    if ([int]$bootstrap.StatusCode -ne 200) { return $false }
    $client.DefaultRequestHeaders.Authorization = $null
    try {
      $response = $client.GetAsync($origin + '/api/health').GetAwaiter().GetResult()
      if ([int]$response.StatusCode -ne 200) { return $false }
      $health = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
      return ($health.ok -eq $true -and $health.service -eq 'buildbook-local-host')
    } finally {
      try { [void]$client.PostAsync($origin + '/api/session/close', $null).GetAwaiter().GetResult() } catch {}
    }
  } catch {
    return $false
  } finally {
    if ($client) { $client.Dispose() }
  }
}
