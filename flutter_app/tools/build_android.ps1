$ErrorActionPreference = 'Stop'

$env:JAVA_HOME = 'D:\Program Files\Android\Android Studio\jbr'
$env:TEMP      = 'D:\AndroidDevelopment\temp'
$env:TMP       = 'D:\AndroidDevelopment\temp'

New-Item -ItemType Directory -Force $env:TEMP | Out-Null

flutter build apk @args
exit $LASTEXITCODE
