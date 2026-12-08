<#
  Open-Gemma4 - roda o Gemma 4 12B em qualquer PC Windows, so com a CPU.

  Uso:
    .\gemma.ps1                 # instala (se precisar) e abre o chat no terminal
    .\gemma.ps1 server          # sobe a interface web + API em http://localhost:8080
    .\gemma.ps1 info            # mostra o que foi detectado na maquina
    .\gemma.ps1 -Quant Q3_K_M   # forca uma versao especifica (Q6_K, Q5_K_M, QAT_Q4, Q3_K_M, IQ2_M, E4B, E2B)

  Instalacao em uma linha (sem baixar o repositorio):
    irm https://raw.githubusercontent.com/OpenWorld-lab/Open-Gemma4/main/gemma.ps1 | iex
#>
param(
    [ValidateSet('chat', 'server', 'info')]
    [string]$Mode = 'chat',
    [string]$Quant = '',
    [int]$Ctx = 0,
    [int]$Threads = 0,
    [int]$Port = 8080
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Versao do llama.cpp fixada: todo mundo roda o mesmo binario.
$LlamaTag = 'b13081'

# Versoes do modelo, da melhor para a mais leve. MinRamGB = RAM total recomendada.
$Models = @(
    @{ Name = 'Q6_K';   Repo = 'unsloth/gemma-4-12b-it-GGUF';         File = 'gemma-4-12b-it-Q6_K.gguf';     SizeGB = 9.8; MinRamGB = 24 },
    @{ Name = 'Q5_K_M'; Repo = 'unsloth/gemma-4-12b-it-GGUF';         File = 'gemma-4-12b-it-Q5_K_M.gguf';   SizeGB = 8.4; MinRamGB = 20 },
    @{ Name = 'QAT_Q4'; Repo = 'google/gemma-4-12B-it-qat-q4_0-gguf'; File = 'gemma-4-12b-it-qat-q4_0.gguf'; SizeGB = 7.0; MinRamGB = 14 },
    @{ Name = 'Q3_K_M'; Repo = 'unsloth/gemma-4-12b-it-GGUF';         File = 'gemma-4-12b-it-Q3_K_M.gguf';   SizeGB = 5.7; MinRamGB = 10 },
    @{ Name = 'IQ2_M';  Repo = 'unsloth/gemma-4-12b-it-GGUF';         File = 'gemma-4-12b-it-UD-IQ2_M.gguf'; SizeGB = 4.2; MinRamGB = 8 },
    @{ Name = 'E4B';    Repo = 'google/gemma-4-E4B-it-qat-q4_0-gguf';  File = 'gemma-4-E4B_q4_0-it.gguf';     SizeGB = 5.2; MinRamGB = 99 },
    @{ Name = 'E2B';    Repo = 'google/gemma-4-E2B-it-qat-q4_0-gguf';  File = 'gemma-4-E2B_q4_0-it.gguf';     SizeGB = 3.4; MinRamGB = 0 }
)

# Pasta de instalacao: ao lado do script, ou ~/open-gemma4 quando rodado via "irm | iex".
if ($PSScriptRoot) { $Root = $PSScriptRoot } else { $Root = Join-Path $HOME 'open-gemma4' }
$BinDir = Join-Path $Root 'bin'
$ModelDir = Join-Path $Root 'models'
New-Item -ItemType Directory -Force $BinDir, $ModelDir | Out-Null

function Say($msg) { Write-Host "[open-gemma4] $msg" -ForegroundColor Cyan }
function Warn($msg) { Write-Host "[open-gemma4] $msg" -ForegroundColor Yellow }

function Get-Download($url, $dest) {
    # curl.exe vem no Windows 10/11; -C - continua downloads interrompidos.
    $tmp = "$dest.part"
    & curl.exe -L --fail --retry 5 --retry-delay 3 -C - -o $tmp $url
    if ($LASTEXITCODE -ne 0) { throw "Falha ao baixar $url" }
    Move-Item -Force $tmp $dest
}

# ---------- deteccao da maquina ----------
$cs = Get-CimInstance Win32_ComputerSystem
$RamGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
$Cores = (Get-CimInstance Win32_Processor | Measure-Object NumberOfCores -Sum).Sum
$CpuName = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim()
$Arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
$FreeDiskGB = [math]::Round((Get-PSDrive ((Get-Item $Root).PSDrive.Name)).Free / 1GB, 1)

if ($Quant) {
    $Model = $Models | Where-Object { $_.Name -eq $Quant } | Select-Object -First 1
    if (-not $Model) { throw "Quant desconhecido: $Quant. Opcoes: $(($Models | ForEach-Object { $_.Name }) -join ', ')" }
} else {
    $Model = $Models | Where-Object { $RamGB -ge $_.MinRamGB } | Select-Object -First 1
}
if ($Threads -le 0) { $Threads = [math]::Max(1, $Cores) }
if ($Ctx -le 0) { if ($RamGB -ge 20) { $Ctx = 8192 } elseif ($RamGB -ge 10) { $Ctx = 4096 } else { $Ctx = 2048 } }

Say "CPU: $CpuName ($Cores nucleos, $Arch)"
Say "RAM: $RamGB GB | Disco livre: $FreeDiskGB GB"
Say "Modelo escolhido: Gemma 4 12B $($Model.Name) (~$($Model.SizeGB) GB) | contexto $Ctx | $Threads threads"
if ($RamGB -lt 8) {
    Warn "Menos de 8 GB de RAM: escolhi o Gemma 4 E2B, a versao pequena, para caber na memoria."
}
if ($Mode -eq 'info') { return }

# ---------- llama.cpp ----------
$Cli = Join-Path $BinDir 'llama-cli.exe'
$Server = Join-Path $BinDir 'llama-server.exe'
if (-not (Test-Path $Server)) {
    $zipName = "llama-$LlamaTag-bin-win-cpu-$Arch.zip"
    Say "Baixando llama.cpp ($zipName)..."
    $zip = Join-Path $Root $zipName
    Get-Download "https://github.com/ggml-org/llama.cpp/releases/download/$LlamaTag/$zipName" $zip
    $tmpDir = Join-Path $Root 'llama-tmp'
    Expand-Archive -Force $zip $tmpDir
    $src = (Get-ChildItem $tmpDir -Recurse -Filter 'llama-server.exe' | Select-Object -First 1).DirectoryName
    if (-not $src) { throw 'llama-server.exe nao encontrado no pacote' }
    Copy-Item -Recurse -Force (Join-Path $src '*') $BinDir
    Remove-Item -Recurse -Force $tmpDir, $zip
}

# ---------- modelo ----------
$ModelPath = Join-Path $ModelDir $Model.File
if (-not (Test-Path $ModelPath)) {
    if ($FreeDiskGB -lt ($Model.SizeGB + 1)) { throw "Disco cheio: precisa de ~$($Model.SizeGB + 1) GB livres, tem $FreeDiskGB GB." }
    Say "Baixando o modelo ($($Model.SizeGB) GB). Se a internet cair, rode de novo que ele continua de onde parou."
    Get-Download "https://huggingface.co/$($Model.Repo)/resolve/main/$($Model.File)" $ModelPath
}

# ---------- rodar (so CPU: -ngl 0) ----------
$common = @('-m', $ModelPath, '-c', $Ctx, '-t', $Threads, '-ngl', '0', '--jinja')
if ($Mode -eq 'server') {
    Say "Abra http://localhost:$Port no navegador (Ctrl+C para parar)."
    & $Server @common --host 127.0.0.1 --port $Port
} else {
    Say "Chat no terminal. Digite /exit para sair."
    & $Cli @common
}
