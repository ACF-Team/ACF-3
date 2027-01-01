# Compiles every shader in this folder into ../fxc with SCell555's ShaderCompile (github.com/SCell555/ShaderCompile)
# Usage: powershell -File build.ps1 -ShaderCompile C:\path\to\ShaderCompile.exe
param([Parameter(Mandatory = $true)][string]$ShaderCompile)

$ErrorActionPreference = "Stop"

$Source = $PSScriptRoot
$Output = Join-Path (Split-Path $Source) "fxc"
$Work   = Join-Path ([IO.Path]::GetTempPath()) ("acf_shaders_" + [Guid]::NewGuid())

New-Item -ItemType Directory -Force $Work, $Output | Out-Null
Copy-Item (Join-Path $Source "*.fxc") $Work

try {
	foreach ($File in Get-ChildItem $Work -Filter "*.fxc") {
		$Version = if ($File.BaseName -like "*_ps20b" -or $File.BaseName -like "*_vs20") { "20b" } else { "30" }

		& $ShaderCompile -ver $Version -shaderpath $Work $File.Name

		if ($LASTEXITCODE -ne 0) { throw "Failed to compile $($File.Name)" }
	}

	Copy-Item (Join-Path $Work "shaders\fxc\*.vcs") $Output
} finally {
	Remove-Item -Recurse -Force $Work
}
