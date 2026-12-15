param([string]$Keystore = "$env:USERPROFILE\KotobaNote-signing\kotobanote.jks", [string]$Alias = "kotobanote")
$ErrorActionPreference = 'Stop'
$Repo = 'longf9339-hash/-'
foreach ($cmd in @('keytool','gh')) { if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "Install $cmd and add it to PATH first." } }
gh auth status
if ($LASTEXITCODE -ne 0) { throw 'Run gh auth login first.' }
if (-not (Test-Path -LiteralPath $Keystore)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Keystore) | Out-Null
    Write-Host 'Creating a new signing baseline. It cannot update APKs signed by a different key.'
    keytool -genkeypair -v -storetype PKCS12 -keystore $Keystore -alias $Alias -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=KotobaNote"
    if ($LASTEXITCODE -ne 0) { throw 'Key creation failed.' }
}
$secret = Read-Host 'Keystore password' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
try { $env:KOTOBANOTE_STORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
$cert = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString()+'.der')
try {
    keytool -exportcert -keystore $Keystore -alias $Alias -storepass:env KOTOBANOTE_STORE_PASSWORD -file $cert
    if ($LASTEXITCODE -ne 0) { throw 'Could not read the certificate. Check alias and password.' }
    $fingerprint = (Get-FileHash -LiteralPath $cert -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host "Certificate SHA256: $fingerprint"
    $answer = Read-Host 'Use this certificate as the permanent baseline? (type YES)'
    if ($answer -cne 'YES') { throw 'Cancelled without updating GitHub secrets.' }
    function Set-RepoSecret([string]$Name,[string]$Value) {
        $Value | gh secret set $Name --repo $Repo
        if ($LASTEXITCODE -ne 0) { throw "Could not set $Name" }
    }
    Set-RepoSecret 'ANDROID_KEYSTORE_BASE64' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($Keystore)))
    Set-RepoSecret 'ANDROID_KEYSTORE_PASSWORD' $env:KOTOBANOTE_STORE_PASSWORD
    Set-RepoSecret 'ANDROID_KEY_PASSWORD' $env:KOTOBANOTE_STORE_PASSWORD
    Set-RepoSecret 'ANDROID_KEY_ALIAS' $Alias
    Set-RepoSecret 'ANDROID_CERT_SHA256' $fingerprint
    Write-Host "Configured. Back up the keystore securely: $Keystore"
    Write-Host 'Run the build workflow from GitHub Actions. Never commit the keystore or password.'
} finally {
    Remove-Item -LiteralPath $cert -Force -ErrorAction SilentlyContinue
    Remove-Item Env:KOTOBANOTE_STORE_PASSWORD -ErrorAction SilentlyContinue
}
