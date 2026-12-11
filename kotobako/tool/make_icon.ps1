# Renders the Kotobako app icon (stacked flashcards with 言 and a red seal) to PNGs.
# Usage: powershell -ExecutionPolicy Bypass -File tool\make_icon.ps1
Add-Type -AssemblyName System.Drawing
$out = Join-Path $PSScriptRoot '..\assets\icon'
New-Item -ItemType Directory -Force $out | Out-Null

function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

# Draws the two cards centred on (512,512), scaled by $s.
function Draw-Cards($g, [float]$s) {
  $ink = [System.Drawing.Color]::FromArgb(255, 0x1B, 0x1B, 0x1B)
  $paper = [System.Drawing.Color]::FromArgb(255, 0xFA, 0xF8, 0xF2)
  $paper2 = [System.Drawing.Color]::FromArgb(255, 0xD8, 0xD2, 0xC4)
  $red = [System.Drawing.Color]::FromArgb(255, 0xD9, 0x53, 0x4F)
  $cw = 560 * $s; $ch = 700 * $s; $rad = 56 * $s

  # back card
  $st = $g.Save()
  $g.TranslateTransform(512 - 34 * $s, 512 + 6 * $s); $g.RotateTransform(-11)
  $path = New-RoundRect (-$cw / 2) (-$ch / 2) $cw $ch $rad
  $g.FillPath((New-Object System.Drawing.SolidBrush $paper2), $path)
  $g.Restore($st)

  # front card
  $st = $g.Save()
  $g.TranslateTransform(512 + 30 * $s, 512 - 4 * $s); $g.RotateTransform(5)
  $shadow = New-RoundRect (-$cw / 2 + 10 * $s) (-$ch / 2 + 18 * $s) $cw $ch $rad
  $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(70, 0, 0, 0))), $shadow)
  $path = New-RoundRect (-$cw / 2) (-$ch / 2) $cw $ch $rad
  $g.FillPath((New-Object System.Drawing.SolidBrush $paper), $path)

  # the kanji
  $font = New-Object System.Drawing.Font('Yu Gothic', [float](330 * $s), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
  $sf = New-Object System.Drawing.StringFormat
  $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
  $g.DrawString([string][char]0x8A00, $font, (New-Object System.Drawing.SolidBrush $ink), (New-Object System.Drawing.RectangleF((-$cw / 2), (-$ch / 2 - 10 * $s), $cw, $ch)), $sf)

  # red seal, bottom right
  $seal = New-RoundRect ($cw / 2 - 150 * $s) ($ch / 2 - 150 * $s) (92 * $s) (92 * $s) (18 * $s)
  $g.FillPath((New-Object System.Drawing.SolidBrush $red), $seal)
  # thin rule under the kanji, like a flashcard's divider
  $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0xE2, 0xDD, 0xD0))), (-$cw / 2 + 70 * $s), ($ch / 2 - 200 * $s), ($cw - 140 * $s), (6 * $s))
  $g.Restore($st)
}

function New-Canvas() {
  $bmp = New-Object System.Drawing.Bitmap 1024, 1024, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'; $g.InterpolationMode = 'HighQualityBicubic'
  return @($bmp, $g)
}

$bgColor = [System.Drawing.Color]::FromArgb(255, 0x1B, 0x1B, 0x1B)

# 1) full icon: ink square + cards (iOS / web / legacy Android)
$bmp, $g = New-Canvas
$g.Clear($bgColor)
Draw-Cards $g 0.92
$bmp.Save((Join-Path $out 'icon.png'), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()

# 2) adaptive foreground: cards only, inside Android's 66% safe zone
$bmp, $g = New-Canvas
$g.Clear([System.Drawing.Color]::Transparent)
Draw-Cards $g 0.6
$bmp.Save((Join-Path $out 'foreground.png'), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()

Write-Output "Icons written to $out"
