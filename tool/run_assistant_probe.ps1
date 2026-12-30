# Run after flutter build apk --debug. The meeting app is never installed or replaced.
param([string]$Serial = "emulator-5554")
$ErrorActionPreference = "Stop"
if ($Serial -notmatch '^emulator-\d+$') { throw "Use an Android emulator" }
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\sdk" }
$bt = "$sdk\build-tools\37.0.0"
$android = "$sdk\platforms\android-37.0\android.jar"
$adb = "$sdk\platform-tools\adb.exe"
$root = Split-Path $PSScriptRoot
$cache = "$env:USERPROFILE\.gradle\caches\modules-2\files-2.1"
$std = (Get-ChildItem "$cache\org.jetbrains.kotlin\kotlin-stdlib" -Recurse -Filter 'kotlin-stdlib-2*.jar' | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
$work = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("mmrprobe-" + [guid]::NewGuid().ToString("N")))
$pkg = "com.minimeeting.probe.p" + [guid]::NewGuid().ToString("N")
function Assert-ProbeExit { if ($LASTEXITCODE -ne 0) { throw "Command failed $LASTEXITCODE" } }
Push-Location $work.FullName
$installed = $false
try {
    $env:MMR_PROBE_CACHE = $cache
    $env:MMR_PROBE_APK = "$root\build\app\outputs\flutter-apk\app-debug.apk"
    @'
import os, pathlib, zipfile
for base, name in [('com.alphacephei/vosk-android/0.3.47','vosk'), ('net.java.dev.jna/jna/5.13.0','jna')]:
    aar=next((pathlib.Path(os.environ['MMR_PROBE_CACHE']) / base).rglob('*.aar'))
    with zipfile.ZipFile(aar) as f:
        pathlib.Path(name+'.jar').write_bytes(f.read('classes.jar'))
'@ | python -
    Assert-ProbeExit
    $cp = "$android;$root\build\app\tmp\kotlin-classes\debug;$std;vosk.jar;jna.jar"
    javac -encoding UTF-8 --release 17 -cp $cp -d . "$PSScriptRoot\AssistantProbe.java"
    Assert-ProbeExit
    & "$bt\d8.bat" --min-api 26 --lib $android --output probe.jar com\minimeeting\mnr_flutter\AssistantProbe.class
    Assert-ProbeExit
    @"
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="$pkg">
 <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="33" />
 <application android:extractNativeLibs="true" android:theme="@android:style/Theme.NoDisplay">
 <activity android:name="com.minimeeting.mnr_flutter.AssistantProbe" android:theme="@android:style/Theme.Translucent.NoTitleBar" android:exported="true"/>
 </application>
</manifest>
"@ | Set-Content AndroidManifest.xml -Encoding ascii
    & "$bt\aapt2.exe" link -I $android --manifest AndroidManifest.xml -o test.apk
    Assert-ProbeExit
    @'
import os, zipfile, re
with zipfile.ZipFile(os.environ['MMR_PROBE_APK']) as src, zipfile.ZipFile('test.apk','a',compression=zipfile.ZIP_DEFLATED) as out:
    dex=[p for p in src.namelist() if re.fullmatch(r'classes\d*\.dex',p)]
    for p in src.namelist():
        if p in dex or p=='assets/vosk-vn.zip' or re.fullmatch('lib/[^/]+/lib(vosk|jnidispatch).so',p):
            out.writestr(p,src.read(p))
    with zipfile.ZipFile('probe.jar') as probe:
        out.writestr('classes%d.dex'%(len(dex)+1),probe.read('classes.dex'))
'@ | python -
    Assert-ProbeExit
    & "$bt\zipalign.exe" 4 test.apk aligned.apk
    Assert-ProbeExit
    & "$bt\apksigner.bat" sign --ks "$env:USERPROFILE\.android\debug.keystore" --ks-pass pass:android aligned.apk
    Assert-ProbeExit
    & $adb -s $Serial install aligned.apk
    Assert-ProbeExit
    $installed = $true
    & $adb -s $Serial shell am start -W -n "$pkg/com.minimeeting.mnr_flutter.AssistantProbe"
    Assert-ProbeExit
    $processId = (& $adb -s $Serial shell pidof $pkg).Trim()
    if (!$processId) { throw 'Emulator failed to launch test process' }
    for ($i=0; $i -lt 80; $i++) {
        Start-Sleep -Seconds 1
        $output = & $adb -s $Serial logcat -d "--pid=$processId" -s MMR-AssistantProbe:I AndroidRuntime:E
        if ($output -match 'PASS|FAIL|FATAL EXCEPTION') {break}
    }
    $output
    if (!($output -match 'PASS')) { throw 'Probe failed or timed out' }
} finally {
    if ($installed) { & $adb -s $Serial uninstall $pkg }
    Pop-Location
    $resolved = (Resolve-Path -LiteralPath $work.FullName).Path
    if ((Split-Path $resolved) -eq (Resolve-Path $env:TEMP).Path -and (Split-Path $resolved -Leaf) -match '^mmrprobe-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
