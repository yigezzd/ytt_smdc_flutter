# 一键发布：提交并推送代码到 GitHub -> 触发 GitHub Actions 构建并上传 TestFlight
# 用法：双击 publish_testflight.bat；或在本目录执行:
#   powershell -ExecutionPolicy Bypass -File .\publish_testflight.ps1          # 正式发布
#   powershell -ExecutionPolicy Bypass -File .\publish_testflight.ps1 -DryRun  # 演练检查，不做任何实际操作
# 前置：git 能免密推送(SSH)、gh 已登录(gh auth login)、仓库已配置 release_testflight.yml 所需 Secrets

param(
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $MyInvocation.MyCommand.Path)

$WorkflowFile = 'release_testflight.yml'

function Fail($text) {
    Write-Host ">>> [失败] $text" -ForegroundColor Red
    exit 1
}

Write-Host "==================================================" -ForegroundColor Magenta
Write-Host "   一键发布：push GitHub -> TestFlight 云构建" -ForegroundColor Magenta
Write-Host "==================================================" -ForegroundColor Magenta
if ($DryRun) {
    Write-Host ">>> 演练模式：只做检查，不会提交 / 推送 / 触发构建" -ForegroundColor Yellow
}

# ---------- 1. 环境检查 ----------
Write-Host "`n>>> 检查环境..." -ForegroundColor Cyan
foreach ($cmd in 'git', 'gh') {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        Fail "未找到 $cmd 命令，请确认已安装并在 PATH 中"
    }
}
git rev-parse --is-inside-work-tree 1>$null
if ($LASTEXITCODE -ne 0) {
    Fail "当前目录不是 git 仓库"
}

$ghOk = $false
try {
    $null = gh auth status 2>&1
    $ghOk = ($LASTEXITCODE -eq 0)
} catch {
    $ghOk = $false
}
if (-not $ghOk) {
    Fail "gh 未登录，请先执行 gh auth login"
}

$branch = (git branch --show-current).Trim()
if (-not $branch) {
    Fail "当前处于 detached HEAD 状态，无法发布"
}

$versionLine = Get-Content pubspec.yaml | Select-String '^version:' | Select-Object -First 1
$appVersion = if ($versionLine) { ($versionLine.Line -replace '^version:\s*', '').Trim() } else { '未知' }

Write-Host "    分支       : $branch" -ForegroundColor Green
Write-Host "    App 版本   : $appVersion  (pubspec.yaml)" -ForegroundColor Green
Write-Host "    触发工作流 : $WorkflowFile" -ForegroundColor Green

# ---------- 2. 查看本地改动 ----------
Write-Host "`n>>> 检查本地改动..." -ForegroundColor Cyan
$changes = @(git status --porcelain)
if ($changes.Count -gt 0) {
    Write-Host "    发现 $($changes.Count) 个未提交改动:" -ForegroundColor Green
    $changes | Select-Object -First 15 | ForEach-Object { Write-Host "      $_" -ForegroundColor Gray }
    if ($changes.Count -gt 15) {
        Write-Host "      ...（共 $($changes.Count) 项）" -ForegroundColor Gray
    }
} else {
    Write-Host "    工作区干净，直接推送当前分支" -ForegroundColor Green
}

# ---------- 3. 确认 ----------
if (-not $DryRun) {
    $answer = Read-Host "`n>>> 继续发布（提交 + 推送 + 触发 TestFlight 构建）? [Y/n]"
    if ($answer -match '^[nN]') {
        Write-Host ">>> 已取消" -ForegroundColor Yellow
        exit 0
    }
}

# ---------- 4. 提交 ----------
if ($changes.Count -gt 0) {
    Write-Host "`n>>> 提交本地改动..." -ForegroundColor Cyan
    $defaultMsg = "deploy: 一键发布 $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    if ($DryRun) {
        Write-Host "    [演练] 将使用默认提交说明: $defaultMsg" -ForegroundColor Yellow
    } else {
        $typed = Read-Host "    提交说明（直接回车使用: $defaultMsg）"
        $msg = if ([string]::IsNullOrWhiteSpace($typed)) { $defaultMsg } else { $typed.Trim() }
        git add -A
        if ($LASTEXITCODE -ne 0) {
            Fail "git add 失败"
        }
        git commit -m $msg
        if ($LASTEXITCODE -ne 0) {
            Fail "git commit 失败，请查看上方输出"
        }
        Write-Host "    已提交: $msg" -ForegroundColor Green
    }
}

# ---------- 5. 推送 ----------
Write-Host "`n>>> 推送到 GitHub (origin/$branch)..." -ForegroundColor Cyan
if ($DryRun) {
    git push --dry-run origin $branch
    if ($LASTEXITCODE -ne 0) {
        Fail "推送演练失败（检查网络 / 代理 / SSH 配置）"
    }
    Write-Host "    [演练] 推送检查通过" -ForegroundColor Yellow
} else {
    git push origin $branch
    if ($LASTEXITCODE -ne 0) {
        Write-Host "    推送被拒绝，尝试 pull --rebase 后重试..." -ForegroundColor Yellow
        git pull --rebase origin $branch
        if ($LASTEXITCODE -ne 0) {
            Fail "pull --rebase 失败，请手动解决冲突后再运行本脚本"
        }
        git push origin $branch
        if ($LASTEXITCODE -ne 0) {
            Fail "推送失败（检查网络 / 代理 / 仓库权限）"
        }
    }
    Write-Host "    已推送" -ForegroundColor Green
}

# ---------- 6. 触发 TestFlight 构建 ----------
Write-Host "`n>>> 触发 TestFlight 构建..." -ForegroundColor Cyan
if ($DryRun) {
    Write-Host "    [演练] 将执行: gh workflow run $WorkflowFile --ref $branch" -ForegroundColor Yellow
    Write-Host "`n[演练完成] 检查全部通过，正式运行时即可完成发布" -ForegroundColor Green
    exit 0
}

gh workflow run $WorkflowFile --ref $branch
if ($LASTEXITCODE -ne 0) {
    Fail "触发工作流失败（检查 gh 权限或仓库 Actions 是否启用）"
}

# 轮询找到本次触发的运行记录
$since = (Get-Date).ToUniversalTime().AddSeconds(-60)
$run = $null
for ($i = 0; $i -lt 15; $i++) {
    Start-Sleep -Seconds 2
    $json = gh run list --workflow=$WorkflowFile --branch $branch --limit 5 --json databaseId,url,createdAt
    if ($LASTEXITCODE -ne 0 -or -not $json) { continue }
    $runs = @($json | ConvertFrom-Json | Where-Object { $_ })
    $run = $runs | Where-Object { [datetime]$_.createdAt -ge $since } | Select-Object -First 1
    if ($run) { break }
}

if ($run) {
    Write-Host "    构建已触发: $($run.url)" -ForegroundColor Green
} else {
    Write-Host "    已触发，但暂未查到运行记录，请到仓库 Actions 页面查看" -ForegroundColor Yellow
}

# ---------- 7. 可选：等待构建结果 ----------
if ($run) {
    $watch = Read-Host "`n>>> 是否等待构建结果（约 10-15 分钟，等待中 Ctrl+C 可退出，不影响云端构建）? [y/N]"
    if ($watch -match '^[yY]') {
        Write-Host "`n>>> 等待构建中..." -ForegroundColor Cyan
        gh run watch $run.databaseId --interval 30 --exit-status
        if ($LASTEXITCODE -eq 0) {
            Write-Host "`n[成功] 已构建并上传 TestFlight，苹果处理几分钟后可在 TestFlight App 中看到" -ForegroundColor Green
        } else {
            Write-Host "`n[失败] 构建失败，查看日志: $($run.url)" -ForegroundColor Red
            exit 1
        }
    }
}

Write-Host "`n[完成] 发布流程结束" -ForegroundColor Green
exit 0
