# Run the helper in isolation. Never load the engine's entry point or user settings.
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot '../native/cleaner.ps1'
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $source).Path, [ref]$null, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$definition = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Clear-OldTemp'
}, $true)
. ([scriptblock]::Create($definition.Extent.Text))

$fixture = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$root = [IO.Directory]::CreateDirectory($fixture)
try {
    [void]$root.CreateSubdirectory('nested')
    foreach ($name in 'old.tmp','upper.TEMP','new.tmp','keep.doc','readonly.tmp','nested/in.tmp') {
        [IO.File]::WriteAllText((Join-Path $fixture $name), 'abc')
    }
    (Get-Item -LiteralPath (Join-Path $fixture 'readonly.tmp')).IsReadOnly = $true
    if ($IsLinux) {
        [void](New-Item -ItemType SymbolicLink -Path (Join-Path $fixture 'link.tmp') -Target (Join-Path $fixture 'keep.doc'))
    }
    $recent = Clear-OldTemp $root ([datetime]::UtcNow.AddDays(-7))
    if ($recent.count -ne 0) { throw 'Deleted a recent file' }
    # Use a future cutoff so file birth time works even on immutable-birth-time systems.
    $cutoff = [datetime]::UtcNow.AddDays(1)
    [IO.File]::SetLastWriteTimeUtc((Join-Path $fixture 'new.tmp'), $cutoff.AddDays(1))
    $result = Clear-OldTemp $root $cutoff
    if ($result.count -ne 2 -or $result.freed -ne 6) { throw ($result | ConvertTo-Json) }
    foreach ($name in 'new.tmp','keep.doc','readonly.tmp','nested/in.tmp') {
        if (-not (Test-Path -LiteralPath (Join-Path $fixture $name))) { throw "Deleted $name" }
    }
    if ($IsLinux -and -not (Test-Path -LiteralPath (Join-Path $fixture 'link.tmp'))) { throw 'Deleted a link' }
    if ((Clear-OldTemp $root $cutoff).count -ne 0) { throw 'Second pass was not empty' }
    Write-Output 'Weekly cleanup fixture passed'
} finally {
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
