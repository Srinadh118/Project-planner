$ErrorActionPreference = 'Stop'

$env:JAVA_HOME = 'D:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_USER_HOME = 'D:\flutter-gradle-cache'
$env:TEMP = 'D:\flutter-gradle-temp'
$env:TMP = 'D:\flutter-gradle-temp'

flutter build apk --debug
exit $LASTEXITCODE
