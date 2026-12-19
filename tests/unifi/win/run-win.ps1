# run-win.ps1: Windows test of unifi-export.ps1 (Windows PowerShell 5.1, no Python, no admin rights).
# A small mock console (C#, TLS on 127.0.0.1 only, two throwaway test certificates) answers from the table
# in cases.json, which make-win.py recorded from the Mac script's reference runs. Each case runs
# unifi-export.ps1 in its own powershell.exe and compares: exit code, message, requests (GET only, same
# paths and order), output file, no canary and no key in any output, and for U1 the JSON itself.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-win.ps1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = Join-Path $here 'unifi-export.ps1'
$work = Join-Path $here 'results'
$cfg = [IO.File]::ReadAllText((Join-Path $here 'cases.json')) | ConvertFrom-Json
$pfxA = Join-Path $here 'test-a.pfx'; $pfxB = Join-Path $here 'test-b.pfx'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;
public class UnifiMock {
    TcpListener listener; X509Certificate2 certA, certB; int swapAfter, conns; string key; volatile bool stopping;
    Dictionary<string, KeyValuePair<int, string>> table = new Dictionary<string, KeyValuePair<int, string>>(StringComparer.Ordinal);
    public List<string> Log = new List<string>();
    public int Port;
    public UnifiMock(string pfxA, string pfxB, string apiKey, int swap) {
        certA = new X509Certificate2(pfxA, "", X509KeyStorageFlags.UserKeySet);
        certB = new X509Certificate2(pfxB, "", X509KeyStorageFlags.UserKeySet);
        key = apiKey; swapAfter = swap;
    }
    public void Add(string method, string path, string query, int status, string body) {
        table[method + " " + path + "?" + query] = new KeyValuePair<int, string>(status, body);
    }
    public void Start() {
        listener = new TcpListener(IPAddress.Loopback, 0); listener.Start();
        Port = ((IPEndPoint)listener.LocalEndpoint).Port;
        Thread t = new Thread(Loop); t.IsBackground = true; t.Start();
    }
    public void Stop() { stopping = true; listener.Stop(); certA.Dispose(); certB.Dispose(); }
    void Loop() {
        while (!stopping) {
            TcpClient c;
            try { c = listener.AcceptTcpClient(); } catch { return; }
            conns++;
            X509Certificate2 cert = (swapAfter > 0 && conns > swapAfter) ? certB : certA;
            Thread t = new Thread(() => Serve(c, cert)); t.IsBackground = true; t.Start();
        }
    }
    static string ReadLine(Stream s) {
        StringBuilder sb = new StringBuilder();
        while (true) {
            int b = s.ReadByte();
            if (b < 0) return sb.Length > 0 ? sb.ToString() : null;
            if (b == '\n') return sb.ToString().TrimEnd('\r');
            sb.Append((char)b);
        }
    }
    void Serve(TcpClient c, X509Certificate2 cert) {
        try {
            using (c) using (SslStream s = new SslStream(c.GetStream(), false)) {
                s.AuthenticateAsServer(cert, false, SslProtocols.Tls12, false);
                while (true) {
                    string line = ReadLine(s);
                    if (line == null || line.Length == 0) return;
                    string[] parts = line.Split(' ');
                    string method = parts[0], target = parts.Length > 1 ? parts[1] : "", hk = null;
                    int clen = 0;
                    while (true) {
                        string h = ReadLine(s);
                        if (h == null) return;
                        if (h.Length == 0) break;
                        int i = h.IndexOf(':');
                        if (i <= 0) continue;
                        string n = h.Substring(0, i).Trim(), v = h.Substring(i + 1).Trim();
                        if (n.Equals("X-API-KEY", StringComparison.OrdinalIgnoreCase)) hk = v;
                        if (n.Equals("Content-Length", StringComparison.OrdinalIgnoreCase)) int.TryParse(v, out clen);
                    }
                    for (int r = 0; r < clen; r++) { if (s.ReadByte() < 0) return; }
                    int q = target.IndexOf('?');
                    string path = q < 0 ? target : target.Substring(0, q), query = q < 0 ? "" : target.Substring(q + 1);
                    bool keyOk = hk == key;
                    lock (Log) { Log.Add(method + "\t" + path + "\t" + query + "\t" + (keyOk ? "1" : "0")); }
                    int status; string body; KeyValuePair<int, string> e;
                    if (method != "GET") { status = 405; body = "{\"statusCode\":405}"; }
                    else if (!keyOk) { status = 401; body = "{\"statusCode\":401,\"statusName\":\"UNAUTHORIZED\"}"; }
                    else if (table.TryGetValue(method + " " + path + "?" + query, out e)) { status = e.Key; body = e.Value; }
                    else { status = 404; body = "{\"statusCode\":404}"; }
                    byte[] bb = Encoding.UTF8.GetBytes(body);
                    byte[] hb = Encoding.ASCII.GetBytes("HTTP/1.1 " + status + " X\r\nContent-Type: application/json\r\nContent-Length: " + bb.Length + "\r\n\r\n");
                    s.Write(hb, 0, hb.Length); s.Write(bb, 0, bb.Length); s.Flush();
                }
            }
        } catch { }
    }
}
'@

function Diff-Json($a, $b, [string]$path) {     # differences between two ConvertFrom-Json values, as text lines
  if ($null -eq $a -or $null -eq $b) { if (-not ($null -eq $a -and $null -eq $b)) { "${path}: '$a' vs '$b'" }; return }
  if ($a -is [Management.Automation.PSCustomObject]) {
    if ($b -isnot [Management.Automation.PSCustomObject]) { "${path}: object vs $($b.GetType().Name)"; return }
    $na = [string[]]@($a.PSObject.Properties | ForEach-Object { $_.Name }); $nb = [string[]]@($b.PSObject.Properties | ForEach-Object { $_.Name })
    [Array]::Sort($na, [StringComparer]::Ordinal); [Array]::Sort($nb, [StringComparer]::Ordinal)
    if (($na -join '|') -cne ($nb -join '|')) { "${path}: keys [$($na -join ', ')] vs [$($nb -join ', ')]"; return }
    foreach ($n in $na) { Diff-Json $a.$n $b.$n "$path.$n" }
    return
  }
  if ($a -is [array]) {
    if ($b -isnot [array]) { "${path}: array vs $($b.GetType().Name)"; return }
    if ($a.Count -ne $b.Count) { "${path}: $($a.Count) vs $($b.Count) items"; return }
    for ($i = 0; $i -lt $a.Count; $i++) { Diff-Json $a[$i] $b[$i] "$path[$i]" }
    return
  }
  if ("$a" -cne "$b" -or ($a -is [string]) -ne ($b -is [string]) -or ($a -is [bool]) -ne ($b -is [bool])) { "${path}: '$a' vs '$b'" }
}

if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
New-Item -ItemType Directory -Path $work | Out-Null
$fpA = (New-Object Security.Cryptography.X509Certificates.X509Certificate2($pfxA, '')).RawData
$fpA = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($fpA)) -replace '-', '').ToLowerInvariant()
$secrets = @($cfg.canaries) + @($cfg.long, $cfg.apiKey) | Select-Object -Unique
"PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition)), unifi-export.ps1 SHA-256 " +
  (Get-FileHash -Algorithm SHA256 -LiteralPath $script).Hash.ToLowerInvariant()
$total = 0
foreach ($c in $cfg.cases) {
  $probs = New-Object System.Collections.Generic.List[string]
  $m = New-Object UnifiMock($pfxA, $pfxB, $cfg.apiKey, [int]$c.swapAfter)
  foreach ($t in @($c.table)) { $m.Add($t.method, $t.path, $t.query, [int]$t.status, $t.body) }
  $m.Start()
  $d = Join-Path $work $c.name; New-Item -ItemType Directory -Path $d | Out-Null
  $out = Join-Path $d 'unifi-export.json'
  if ($c.outExists) { [IO.File]::WriteAllText($out, "old`n") }
  $addr = if ($c.host) { $c.host } else { "127.0.0.1:$($m.Port)" }
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" "{1}" "{2}"' -f $script, $addr, $out
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $p = [Diagnostics.Process]::Start($psi)
  $so = $p.StandardOutput.ReadToEndAsync(); $se = $p.StandardError.ReadToEndAsync()
  $p.StandardInput.WriteLine($c.key); $p.StandardInput.Close()
  if (-not $p.WaitForExit(300000)) { $p.Kill(); $probs.Add('timeout after 5 minutes') }
  $stdout = $so.Result; $stderr = $se.Result; $rc = $p.ExitCode
  Start-Sleep -Milliseconds 200; $m.Stop()
  [IO.File]::WriteAllText((Join-Path $d 'stdout.txt'), $stdout + "`n---- stderr`n" + $stderr)

  if ($rc -ne [int]$c.rc) { $probs.Add("exit code $rc, expected $($c.rc): " + $stderr.Trim().Substring(0, [Math]::Min(300, $stderr.Trim().Length))) }
  if ($c.stderr -and $stderr -notlike "*$($c.stderr)*") { $probs.Add("message missing: $($c.stderr)") }
  $log = @($m.Log | ForEach-Object { $_ })
  $want = @($c.requests | ForEach-Object { ($_ -join "`t") })
  $got = @($log | ForEach-Object { ($_ -split "`t")[0..2] -join "`t" })
  if (($got -join "`n") -cne ($want -join "`n")) {
    $probs.Add("requests differ: $($got.Count) made, $($want.Count) expected")
    for ($i = 0; $i -lt [Math]::Max($got.Count, $want.Count); $i++) {
      $g = if ($i -lt $got.Count) { $got[$i] } else { '-' }; $w = if ($i -lt $want.Count) { $want[$i] } else { '-' }
      if ($g -cne $w) { $probs.Add("  first difference at $($i): made '$g', expected '$w'"); break }
    }
  }
  if ($log | Where-Object { ($_ -split "`t")[0] -cne 'GET' }) { $probs.Add('non-GET request') }
  $exists = Test-Path -LiteralPath $out
  if ($c.outExists) { if ([IO.File]::ReadAllText($out) -cne "old`n") { $probs.Add('existing output overwritten') } }
  elseif ($exists -ne [bool]$c.output) { $probs.Add("output file exists: $exists, expected $($c.output)") }
  $blob = $stdout + $stderr + $(if ($exists) { [IO.File]::ReadAllText($out) } else { '' })
  $leak = @($secrets | Where-Object { $blob.Contains($_) })
  if ($leak.Count) { $probs.Add('SECRET LEAK: ' + ($leak -join ', ')) }
  if ($c.name -eq 'U1-full' -and $exists) {
    $o = [IO.File]::ReadAllText($out) | ConvertFrom-Json
    if ($o.console.certificateSha256 -cne $fpA) { $probs.Add("certificate fingerprint $($o.console.certificateSha256), expected $fpA") }
    $o.PSObject.Properties.Remove('generated'); $o.console.PSObject.Properties.Remove('address'); $o.console.PSObject.Properties.Remove('certificateSha256')
    $diff = @(Diff-Json $o $c.expected '')
    if ($diff.Count) { $probs.Add("JSON differs from the Mac script in $($diff.Count) place(s), first: " + (($diff | Select-Object -First 5) -join ' | ')) }
    if ($stdout -notlike '*Delete the API key*') { $probs.Add('no reminder to delete the key') }
  }
  '{0,-26} {1}' -f $c.name, $(if ($probs.Count) { 'FAIL' } else { 'PASS' })
  foreach ($x in $probs) { "       - $x" }
  $total += $probs.Count
}
"problems: $total (details in $work)"
