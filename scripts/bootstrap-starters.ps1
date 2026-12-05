$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Temp = Join-Path $env:TEMP ("white-cloud-starters-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $Temp | Out-Null

function Copy-RepoContents($Source, $Target) {
    if (Test-Path $Target) {
        Get-ChildItem -Force $Target | Remove-Item -Recurse -Force
    } else {
        New-Item -ItemType Directory -Path $Target | Out-Null
    }
    Get-ChildItem -Force $Source | Where-Object { $_.Name -ne ".git" } | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination $Target -Recurse -Force
    }
}

try {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw "Git is required. Install Git for Windows and retry." }

    Write-Host "Importing official FastAPI template as a reference..."
    git clone --depth 1 https://github.com/fastapi/full-stack-fastapi-template.git (Join-Path $Temp "fastapi-template")
    Copy-RepoContents (Join-Path $Temp "fastapi-template") (Join-Path $Root "vendor/fastapi-full-stack-template")

    Write-Host "Importing Next.js admin starter..."
    git clone --depth 1 https://github.com/Kiranism/next-shadcn-dashboard-starter.git (Join-Path $Temp "admin-template")
    Copy-RepoContents (Join-Path $Temp "admin-template") (Join-Path $Root "apps/admin-web")

    Write-Host "Importing Flutter starter..."
    git clone --depth 1 https://github.com/MiguelCovarrubiasdaiz/flutter-structure.git (Join-Path $Temp "flutter-template")
    Copy-RepoContents (Join-Path $Temp "flutter-template") (Join-Path $Root "apps/customer-app")
    Copy-RepoContents (Join-Path $Temp "flutter-template") (Join-Path $Root "apps/staff-app")

    foreach ($App in @("customer-app", "staff-app")) {
        $AppDir = Join-Path $Root "apps/$App"
        if ($App -eq "customer-app") { $Package = "white_cloud_customer" } else { $Package = "white_cloud_staff" }
        $Pubspec = Join-Path $AppDir "pubspec.yaml"
        if (Test-Path $Pubspec) {
            $Content = Get-Content $Pubspec -Raw
            $Content = [regex]::Replace($Content, "(?m)^name:\s*[^\s]+", "name: $Package", 1)
            Set-Content -Path $Pubspec -Value $Content -Encoding utf8 -NoNewline
        }
        Get-ChildItem -Path $AppDir -Filter *.dart -Recurse -File | ForEach-Object {
            $Content = Get-Content $_.FullName -Raw
            $Content = $Content.Replace("package:flutter_template/", "package:$Package/")
            Set-Content -Path $_.FullName -Value $Content -Encoding utf8 -NoNewline
        }
    }

    Write-Host "Starter import complete. Review docs/STARTER_IMPORT_STATUS.md and each imported README."
    Write-Warning "Remove Clerk/SaaS authentication from the admin starter and replace demo Flutter auth before production use."
}
finally {
    Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}
