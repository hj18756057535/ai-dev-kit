$ErrorActionPreference = 'Stop'
$env:PYTHONUTF8 = '1'
$cache = if ($env:FII_PPT_CACHE) { $env:FII_PPT_CACHE } else { Join-Path $HOME '.cache/fii-ppt' }
$paths = @($env:FII_PPT_PYTHON, (Join-Path $HOME '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe'))
$paths += @(Get-ChildItem -Path "$cache/python/cpython-3.12*/python.exe" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
$paths += @(Get-Command python,python3 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
$py = $null
foreach ($path in $paths) {
    if (!$path -or $path -match '\\WindowsApps\\' -or !(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $real = & $path -X utf8 -c 'import sys;print(sys.executable) if sys.version_info>=(3,10) else sys.exit(1)' 2>$null
    if ($LASTEXITCODE -eq 0 -and $real) { $py = $real; break }
}
if (!$py) {
    if ($env:FII_PPT_OFFLINE -eq '1') { throw 'Offline: set FII_PPT_PYTHON to Python >= 3.10.' }
    $uv = (Get-Command uv.exe -CommandType Application -ErrorAction SilentlyContinue | Where-Object { $_.Source -notmatch '\\shims\\' } | Select-Object -First 1).Source
    if (!$uv) {
        $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'win_arm64' } else { 'win_amd64' }
        $uv = Join-Path $cache 'uv/tools/uv.exe'
        if (!(Test-Path -LiteralPath $uv)) {
            $meta = Invoke-RestMethod -Uri 'https://pypi.org/pypi/uv/0.9.18/json'
            $wheel = $meta.urls | Where-Object { $_.filename.EndsWith("-$arch.whl") } | Select-Object -First 1
            if (!$wheel -or !$wheel.url.StartsWith('https://files.pythonhosted.org/')) { throw 'No trusted uv wheel' }
            $dir = New-Item -ItemType Directory -Force -Path (Join-Path $cache 'uv/tools')
            $zip = Join-Path $cache 'uv/uv.zip'
            Invoke-WebRequest -UseBasicParsing -Uri $wheel.url -OutFile $zip
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne $wheel.digests.sha256) { throw 'uv checksum mismatch' }
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $pkg = [IO.Compression.ZipFile]::OpenRead($zip)
            try {
                $entry = $pkg.Entries | Where-Object { $_.Name -eq 'uv.exe' } | Select-Object -First 1
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $uv)
            } finally { $pkg.Dispose() }
        }
    }
    $env:UV_PYTHON_INSTALL_DIR = Join-Path $cache 'python'
    & $uv python install 3.12 --no-bin
    if ($LASTEXITCODE) { throw 'Python installation failed' }
    $py = & $uv python find --managed-python 3.12
    if ($LASTEXITCODE) { throw 'Python unavailable' }
}
& $py -X utf8 -B (Join-Path $PSScriptRoot '../engine/cli.py') @args
exit $LASTEXITCODE
