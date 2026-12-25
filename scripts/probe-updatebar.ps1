# temporary (round 191o): the released 0.1.35's update bar on the real screen: where the buttons are, and what a click on the DRAWN "What's new" does
$ErrorActionPreference = 'Stop'; if ($env:GITHUB_ACTIONS -ne 'true') { throw 'runner only' }
Add-Type -AssemblyName System.Drawing, System.Windows.Forms, UIAutomationClient, UIAutomationTypes
Add-Type 'using System; using System.Runtime.InteropServices; public static class In { [DllImport("user32.dll")] public static extern bool SetCursorPos (int x, int y); [DllImport("user32.dll")] public static extern void mouse_event (uint f, int x, int y, int d, IntPtr e); }'
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force } catch { }
New-Item -ItemType Directory out | Out-Null
function Shot ($n) { $i = New-Object Drawing.Bitmap 1920, 1080; $g = [Drawing.Graphics]::FromImage($i); $g.CopyFromScreen(0, 0, 0, 0, $i.Size); $i.Save("$PWD\out\$n.png"); $g.Dispose(); $i.Dispose() }
function Click ($x, $y) { [void][In]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 300; [In]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 80; [In]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero); Start-Sleep 4 }
function Bar ($id) { $A = [Windows.Automation.AutomationElement]; $r = @{}
  $c = New-Object Windows.Automation.PropertyCondition $A::ProcessIdProperty, $id; $b = New-Object Windows.Automation.PropertyCondition $A::ControlTypeProperty, ([Windows.Automation.ControlType]::Button)
  foreach ($w in $A::RootElement.FindAll([Windows.Automation.TreeScope]::Children, $c)) { foreach ($e in $w.FindAll([Windows.Automation.TreeScope]::Descendants, $b)) { if ($e.Current.Name -in "What's new", 'Skip this version', 'Update') { $r[$e.Current.Name] = $e.Current.BoundingRectangle } } }; $r }
gh release download v0.1.35-beta -R $env:GITHUB_REPOSITORY -p 'LYNX-*-setup-x64.exe*' -D base
$s = Get-ChildItem base\* | select -First 1; $s = Rename-Item $s.FullName 'old-setup-x64.exe' -PassThru; Start-Process $s.FullName -ArgumentList '/S' -Wait
$exe = "$env:LOCALAPPDATA\Programs\LYNX\LYNX.exe"; New-Item -ItemType Directory fx | Out-Null
$list = @(@{ tag_name = 'v0.1.35.1-beta'; name = 'LYNX SHARE 0.1.35.1-beta'; body = 'candidate'; html_url = 'https://example.invalid/'; draft = $false; prerelease = $true; assets = @(@{ name = 'LYNX-0.1.35.1-beta-setup-x64.exe'; browser_download_url = 'http://127.0.0.1:8765/none.exe'; size = 5 }, @{ name = 'SHA256SUMS.txt'; browser_download_url = 'http://127.0.0.1:8765/none.txt'; size = 5 }) })
[IO.File]::WriteAllText("$PWD\fx\releases.json", (ConvertTo-Json -InputObject $list -Depth 6)); $srv = Start-Process python -ArgumentList '-m', 'http.server', '8765', '--bind', '127.0.0.1', '--directory', "$PWD\fx" -PassThru -WindowStyle Hidden
$env:LYNX_TEST_MODE = '1'; $env:LYNX_UPDATE_URL = 'http://127.0.0.1:8765/releases.json'
foreach ($case in 'gpu-window', 'gpu-maximised', 'cpu-window') {
  $p = "$PWD\p-$case"; New-Item -ItemType Directory "$p\LYNX" | Out-Null; [IO.File]::WriteAllText("$p\LYNX\language.txt", 'en'); [IO.File]::WriteAllText("$p\LYNX\ui-options.txt", "layoutStyle=pattern`nuiScale=100`n"); [IO.File]::WriteAllText("$p\LYNX\setup-done.txt", 'x')
  if ($case -like 'cpu*') { [IO.File]::WriteAllText("$p\LYNX\gpu-rendering.txt", '0') }
  $env:LYNX_PROFILE_DIR = $p; $a = Start-Process $exe -PassThru -WindowStyle $(if ($case -like '*max*') { 'Maximized' } else { 'Normal' })
  for ($k = 0; $k -lt 60; $k++) { Start-Sleep 1; $b = Bar $a.Id; if ($b['Update']) { break } }; Start-Sleep 3; $b = Bar $a.Id
  "== $case"; $b.Keys | % { "real '$_': $([int]$b[$_].Left)..$([int]$b[$_].Right) x $([int]$b[$_].Top)..$([int]$b[$_].Bottom)" }; Shot "$case-1"
  if ($case -eq 'gpu-window') { Click 1640 155; 'clicked the drawn "What''s new" at 1640,155'; Shot "$case-2"; $b = Bar $a.Id; "Update still offered: $([bool]$b['Update'])" }
  Get-Content "$p\Temp\LYNX-update\update.log" -ErrorAction SilentlyContinue | % { "  log: $_" }
  Stop-Process -Id $a.Id -Force; Start-Sleep 2
}
Stop-Process -Id $srv.Id -Force
