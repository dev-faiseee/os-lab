<# :
@echo off
set "SELF=%~f0"
powershell -NoProfile -Command "iex (Get-Content -Raw -LiteralPath $env:SELF)"
pause
exit /b
#>
$ErrorActionPreference = 'Stop'
$outDir = Split-Path -Parent $env:SELF
Add-Type -AssemblyName System.Drawing, System.Windows.Forms, System.IO.Compression, System.IO.Compression.FileSystem
Add-Type @"
using System; using System.Runtime.InteropServices;
public struct RECT { public int Left, Top, Right, Bottom; }
public static class W {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int t, bool r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[void][W]::SetProcessDPIAware()

# fresh working folder, so old files never get in the way
$work = Join-Path $env:USERPROFILE 'LabExam'
if (Test-Path $work) { $work = $work + '_' + (Get-Date -Format 'HHmmss') }
New-Item -ItemType Directory -Path $work | Out-Null
$shots = Join-Path $work '_screenshots'
New-Item -ItemType Directory -Path $shots | Out-Null
$run = Join-Path $work 'run'
New-Item -ItemType Directory -Path $run | Out-Null

$title = 'OSLabExam' + (Get-Random)
$hostProc = Start-Process conhost.exe -ArgumentList "cmd.exe /k title $title" -WorkingDirectory $run -PassThru
$h = [IntPtr]::Zero
for ($i = 0; $i -lt 50 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 200; foreach ($t in @($title, "Administrator:  $title", "Administrator: $title")) { if ($h -eq [IntPtr]::Zero) { $h = [W]::FindWindow('ConsoleWindowClass', $t) } } }
if ($h -eq [IntPtr]::Zero) { throw 'Could not open the CMD window.' }
$cmdId = (Get-CimInstance Win32_Process -Filter "ParentProcessId=$($hostProc.Id) AND Name='cmd.exe'").ProcessId
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
[void][W]::MoveWindow($h, 0, 0, [Math]::Min(1100, $screen.Width), $screen.Height, $true)
Start-Sleep 1

function Send-Line([string]$text) {
  foreach ($c in $text.ToCharArray()) { [void][W]::PostMessage($h, 0x102, [IntPtr][int]$c, [IntPtr]::Zero) }
  [void][W]::PostMessage($h, 0x102, [IntPtr]13, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 900
  if ($cmdId) {
    for ($i = 0; $i -lt 180; $i++) {
      $busy = Get-CimInstance Win32_Process -Filter "ParentProcessId=$cmdId" | Where-Object { $_.Name -notmatch 'notepad|conhost' }
      if (-not $busy) { break }
      Start-Sleep -Milliseconds 500
    }
  }
  for ($i = 0; $i -lt 180; $i++) {
    $sb = New-Object System.Text.StringBuilder 512
    [void][W]::GetWindowText($h, $sb, 512)
    if (-not $sb.ToString().Contains("$title - ")) { break }
    Start-Sleep -Milliseconds 500
  }
  Start-Sleep -Milliseconds 1500
}

function Save-Window([IntPtr]$win, [string]$path) {
  $r = New-Object RECT
  [void][W]::GetWindowRect($win, [ref]$r)
  $bmp = New-Object System.Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $dc = $g.GetHdc()
  [void][W]::PrintWindow($win, $dc, 2)
  $g.ReleaseHdc($dc); $g.Dispose()
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}

$images = @{}
function Test-HasText([string]$path) {
  # anything bright below the first two text rows?
  $b = New-Object System.Drawing.Bitmap $path
  $found = $false
  for ($y = 70; $y -lt $b.Height - 10 -and -not $found; $y += 3) {
    for ($x = 10; $x -lt 500; $x += 2) { if ($b.GetPixel($x, $y).R -gt 100) { $found = $true; break } }
  }
  $b.Dispose(); return $found
}
function Do-Task([int]$n, [string[]]$commands, [switch]$Long) {
  Write-Host "Task $n ..."
  Send-Line 'cls'
  foreach ($c in $commands) { Send-Line $c }
  $list = @()
  if (-not $Long) {
    $p = Join-Path $shots "q$n.png"; Save-Window $h $p; $list += $p
  } else {
    # long output: go to the top and capture page by page
    [void][W]::PostMessage($h, 0x115, [IntPtr]6, [IntPtr]::Zero); Start-Sleep 1
    $last = ''
    for ($page = 1; $page -le 12; $page++) {
      $p = Join-Path $shots "q${n}_$page.png"; Save-Window $h $p
      $hash = (Get-FileHash $p).Hash
      if ($hash -eq $last -or ($page -gt 1 -and -not (Test-HasText $p))) { break }
      $last = $hash; $list += $p
      [void][W]::PostMessage($h, 0x115, [IntPtr]3, [IntPtr]::Zero); Start-Sleep -Milliseconds 700
    }
    [void][W]::PostMessage($h, 0x115, [IntPtr]7, [IntPtr]::Zero); Start-Sleep -Milliseconds 500
  }
  $images[$n] = $list
}

Do-Task 1 'cd'
Do-Task 2 'mkdir OS_Project', 'dir'
Do-Task 3 'cd OS_Project', 'mkdir Students Teachers Reports', 'dir'
Do-Task 4 'cd Students', 'cd'
Do-Task 5 'type nul > student1.txt', 'type nul > student2.txt', 'type nul > student3.txt', 'dir'
Do-Task 6 'echo Name: Faisal Ali> student1.txt', 'echo Registration Number: 4-48-2024-012>> student1.txt', 'type student1.txt'
Do-Task 7 'type student1.txt', 'type student2.txt', 'type student3.txt'
Do-Task 8 'copy student1.txt ..\Reports\', 'dir ..\Reports'
Do-Task 9 'ren student2.txt record.txt', 'dir'
Do-Task 10 'move student3.txt ..\Reports\', 'dir ..\Reports'
Do-Task 11 'findstr /i "Ali" student1.txt'
Do-Task 12 'cd ..', 'dir /s' -Long
Do-Task 13 'tasklist' -Long
# Notepad must be open before it can be found, so 15 runs before 14
Do-Task 15 'start notepad'
Start-Sleep 2
$np = [W]::FindWindow('Notepad', [NullString]::Value)
if ($np -ne [IntPtr]::Zero) { $p = Join-Path $shots 'q15_notepad.png'; Save-Window $np $p; $images[15] += $p }
Do-Task 14 'tasklist | findstr /i notepad'
Do-Task 16 'tasklist /fi "imagename eq notepad.exe"'
Do-Task 17 'systeminfo' -Long
Do-Task 18 'hostname'
Do-Task 19 'echo %date% %time%'
Do-Task 20 'ipconfig' -Long
Send-Line 'exit'

# ---------- build the Word document ----------
$questions = @(
 'Display the current working directory.',
 'Create a main folder named OS_Project.',
 'Inside it, create three folders: Students, Teachers, Reports.',
 'Navigate to the Students folder.',
 'Create three text files: student1.txt, student2.txt and student3.txt.',
 'Write your name and registration number in student1.txt.',
 'Display the contents of all three files.',
 'Copy student1.txt into the Reports folder.',
 'Rename student2.txt to record.txt.',
 'Move student3.txt into the Reports folder.',
 'Search for the word Ali inside student1.txt.',
 'Display all files and folders using CMD.',
 'Display all currently running processes.',
 'Find the Notepad process using CMD.',
 'Open Notepad using CMD.',
 'Display the process ID (PID) of Notepad.',
 'Display complete system information.',
 'Display the computer hostname.',
 'Display the current date and time.',
 'Display the IP configuration of the computer.')
$answers = @(
 'cd', 'mkdir OS_Project', 'cd OS_Project  |  mkdir Students Teachers Reports', 'cd Students',
 'type nul > student1.txt  |  type nul > student2.txt  |  type nul > student3.txt',
 'echo Name: Faisal Ali> student1.txt  |  echo Registration Number: 4-48-2024-012>> student1.txt',
 'type student1.txt  |  type student2.txt  |  type student3.txt', 'copy student1.txt ..\Reports\', 'ren student2.txt record.txt',
 'move student3.txt ..\Reports\', 'findstr /i "Ali" student1.txt', 'dir /s', 'tasklist',
 'tasklist | findstr /i notepad', 'start notepad', 'tasklist /fi "imagename eq notepad.exe"',
 'systeminfo', 'hostname', 'echo %date% %time%', 'ipconfig')

function Esc($s) { [System.Security.SecurityElement]::Escape($s) }
function Para($text, $size = 22, [switch]$Bold, [switch]$Center, [switch]$Keep) {
  $pp = ''; if ($Keep) { $pp += '<w:keepNext/>' }; if ($Center) { $pp += '<w:jc w:val="center"/>' }
  $b = ''; if ($Bold) { $b = '<w:b/>' }
  "<w:p><w:pPr>$pp</w:pPr><w:r><w:rPr>$b<w:sz w:val=`"$size`"/></w:rPr><w:t xml:space=`"preserve`">$(Esc $text)</w:t></w:r></w:p>"
}

$body = New-Object System.Text.StringBuilder
[void]$body.Append((Para 'Lab Exam' 48 -Bold -Center))
[void]$body.Append('<w:tbl><w:tblPr><w:tblW w:w="9000" w:type="dxa"/><w:jc w:val="center"/><w:tblBorders>')
foreach ($s in 'top','left','bottom','right','insideH','insideV') { [void]$body.Append("<w:$s w:val=`"single`" w:sz=`"8`"/>") }
[void]$body.Append('</w:tblBorders></w:tblPr><w:tblGrid><w:gridCol w:w="3000"/><w:gridCol w:w="6000"/></w:tblGrid>')
foreach ($row in @(@('Name','Faisal Ali'), @('Roll Number','4-48-2024-012'), @('Course','Operating System'), @('Program','SET'))) {
  [void]$body.Append("<w:tr><w:tc><w:tcPr><w:tcW w:w=`"3000`" w:type=`"dxa`"/></w:tcPr>$(Para $row[0] 24 -Bold)</w:tc><w:tc><w:tcPr><w:tcW w:w=`"6000`" w:type=`"dxa`"/></w:tcPr>$(Para $row[1] 24)</w:tc></w:tr>")
}
[void]$body.Append('</w:tbl>')

$rels = New-Object System.Text.StringBuilder
$media = @()
$id = 0
for ($n = 1; $n -le 20; $n++) {
  [void]$body.Append((Para "Question $n. $($questions[$n-1])" 26 -Bold -Keep))
  [void]$body.Append((Para "Answer $n. $($answers[$n-1])" 22 -Keep))
  [void]$body.Append((Para 'Input and output screenshot:' 20 -Keep))
  foreach ($img in $images[$n]) {
    $id++
    $pic = [System.Drawing.Image]::FromFile($img)
    $scale = [Math]::Min(1.0, [Math]::Min(5700000 / ($pic.Width * 9525), 7500000 / ($pic.Height * 9525)))
    $cx = [long]($pic.Width * 9525 * $scale); $cy = [long]($pic.Height * 9525 * $scale)
    $pic.Dispose()
    $media += ,@("word/media/image$id.png", $img)
    [void]$rels.Append("<Relationship Id=`"rId$id`" Type=`"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image`" Target=`"media/image$id.png`"/>")
    [void]$body.Append("<w:p><w:r><w:drawing><wp:inline><wp:extent cx=`"$cx`" cy=`"$cy`"/><wp:docPr id=`"$id`" name=`"image$id`"/><a:graphic><a:graphicData uri=`"http://schemas.openxmlformats.org/drawingml/2006/picture`"><pic:pic><pic:nvPicPr><pic:cNvPr id=`"$id`" name=`"image$id`"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed=`"rId$id`"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x=`"0`" y=`"0`"/><a:ext cx=`"$cx`" cy=`"$cy`"/></a:xfrm><a:prstGeom prst=`"rect`"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>")
  }
}

$docXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>' + $body.ToString() + '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1000" w:right="1000" w:bottom="1000" w:left="1000"/></w:sectPr></w:body></w:document>'

$docx = Join-Path $outDir 'Lab Exam Faisal Ali.docx'
if (Test-Path $docx) { Remove-Item $docx }
$zip = [System.IO.Compression.ZipFile]::Open($docx, 'Create')
function Add-Text($name, $text) {
  $w = New-Object System.IO.StreamWriter($zip.CreateEntry($name).Open())
  $w.Write($text); $w.Dispose()
}
Add-Text '[Content_Types].xml' '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
Add-Text '_rels/.rels' '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
Add-Text 'word/_rels/document.xml.rels' ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + $rels.ToString() + '</Relationships>')
Add-Text 'word/document.xml' $docXml
foreach ($m in $media) { [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $m[1], $m[0]) }
$zip.Dispose()
Write-Host "Done: $docx"
Invoke-Item $docx
