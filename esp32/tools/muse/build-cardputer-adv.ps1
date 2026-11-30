# Windows (PowerShell) equivalent of `tools/muse/board.sh build cardputer-adv`.
# Needs ESP-IDF v6.0.3 installed natively (install.ps1 esp32s3). Set IDF_PATH
# to it, or it defaults to C:\esp\esp-idf-v6.
# Usage: powershell -ExecutionPolicy Bypass -File tools\muse\build-cardputer-adv.ps1
# Output: build-muse-m5stack-cardputer-adv\ (flash with esptool "@flash_args").
$ErrorActionPreference = 'Continue'
$idf = if ($env:IDF_PATH) { $env:IDF_PATH } else { 'C:\esp\esp-idf-v6' }
. (Join-Path $idf 'export.ps1') | Out-Null
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..\..'))
$B = 'build-muse-m5stack-cardputer-adv'
Remove-Item -Recurse -Force managed_components, dependencies.lock -ErrorAction SilentlyContinue
idf.py -B $B -DIDF_TARGET=esp32s3 "-DSDKCONFIG=$B/sdkconfig" `
  "-DSDKCONFIG_DEFAULTS=sdkconfig.defaults;devices/sdkconfig.muse;devices/sdkconfig.muse-m5stack-cardputer-adv" `
  build
$rc = $LASTEXITCODE
Remove-Item -Recurse -Force managed_components, dependencies.lock -ErrorAction SilentlyContinue
exit $rc
