Add-Type -AssemblyName System.Drawing

$projectRoot = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $projectRoot 'assets/icon.png'
$source = [System.Drawing.Image]::FromFile($sourcePath)

function Save-ScaledIcon([string]$Destination, [int]$Size) {
  $bitmap = New-Object System.Drawing.Bitmap($Size, $Size)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
  $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
  $graphics.DrawImage($source, 0, 0, $Size, $Size)
  $bitmap.Save($Destination, [System.Drawing.Imaging.ImageFormat]::Png)
  $graphics.Dispose()
  $bitmap.Dispose()
}

$androidSizes = @{
  'mipmap-mdpi' = 48
  'mipmap-hdpi' = 72
  'mipmap-xhdpi' = 96
  'mipmap-xxhdpi' = 144
  'mipmap-xxxhdpi' = 192
}
foreach ($density in $androidSizes.Keys) {
  $destination = Join-Path $projectRoot "android/app/src/main/res/$density/ic_launcher.png"
  Save-ScaledIcon $destination $androidSizes[$density]
}

$appIconPath = Join-Path $projectRoot 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
$appIconContents = Get-Content (Join-Path $appIconPath 'Contents.json') -Raw | ConvertFrom-Json
foreach ($entry in $appIconContents.images) {
  $points = [double]($entry.size -split 'x')[0]
  $scale = [int]($entry.scale -replace 'x', '')
  $pixels = [int][Math]::Round($points * $scale)
  $destination = Join-Path $appIconPath $entry.filename
  Save-ScaledIcon $destination $pixels
}
$source.Dispose()
