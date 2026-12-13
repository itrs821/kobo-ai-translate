# Kobo AI 翻譯 一鍵安裝：在 Kobo 原本閱讀器的選字選單加「AI 翻譯」（Gemini）
# 用法：Kobo 用 USB 接上電腦並點「連接」後，雙擊 install.bat（或執行這個腳本）。
# 不會放入 API key；已經填好 key 的設定檔不會被覆蓋。

param(
    [string]$Target,      # 測試用：指定 Kobo 根目錄；平常不用填
    [switch]$NoKeyPrompt  # 測試用：不詢問 API key
)

$ErrorActionPreference = 'Stop'
$pkg = Join-Path $PSScriptRoot 'package'

function Say($msg, $color = 'Gray') { Write-Host $msg -ForegroundColor $color }

# 版本
$verFile = Join-Path $PSScriptRoot 'VERSION'
$version = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { '?' }
Say "Kobo AI 翻譯 v$version" 'Cyan'

# 0. 第一次使用：自動下載 NickelMenu 與 KOReader（各取官方 GitHub 最新版）
function Get-Package($file, $repo, $pattern) {
    $dst = Join-Path $pkg $file
    if (Test-Path $dst) { return }
    Say "  下載 $file（$repo 最新版，只有第一次需要）..." 'Cyan'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -UseBasicParsing
    $asset = $rel.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
    if (-not $asset) { throw "在 $repo 找不到 $pattern" }
    $tmp = "$dst.part"
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest $asset.browser_download_url -OutFile $tmp -UseBasicParsing
    Move-Item $tmp $dst -Force
    Say "✓ 已下載 $($asset.name)" 'Green'
}
try {
    Get-Package 'KoboRoot.tgz' 'pgaskin/NickelMenu' '^KoboRoot\.tgz$'
    Get-Package 'koreader-kobo.zip' 'koreader/koreader' '^koreader-kobo-v.*\.zip$'
} catch {
    Say "下載失敗：$($_.Exception.Message)" 'Red'
    Say '請確認電腦有網路後再執行一次；或手動下載後放進 package 資料夾：' 'Red'
    Say '  https://github.com/pgaskin/NickelMenu/releases  → KoboRoot.tgz'
    Say '  https://github.com/koreader/koreader/releases   → koreader-kobo-v….zip（改名為 koreader-kobo.zip）'
    exit 1
}

# 1. 找 Kobo
$kobo = $null
if ($Target) {
    if (Test-Path (Join-Path $Target '.kobo')) { $kobo = $Target }
} else {
    foreach ($d in (Get-PSDrive -PSProvider FileSystem)) {
        if (Test-Path (Join-Path $d.Root '.kobo')) { $kobo = $d.Root; break }
    }
}
if (-not $kobo) {
    Say '找不到 Kobo。請用 USB 接上，並在 Kobo 上點「連接」後再執行一次。' 'Red'
    exit 1
}
Say "找到 Kobo：$kobo" 'Cyan'
$adds = Join-Path $kobo '.adds'

# 2. 讓 Kobo 不掃描隱藏資料夾（否則 KOReader 的檔案會被當成書顯示在首頁）
$conf = Join-Path $kobo '.kobo\Kobo\Kobo eReader.conf'
$exclude = 'ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)'
if (Test-Path $conf) {
    $text = [IO.File]::ReadAllText($conf)
    if ($text -notmatch '(?m)^ExcludeSyncFolders=') {
        Copy-Item $conf "$conf.bak" -Force
        if ($text -match '(?m)^\[FeatureSettings\]\r?\r\n') {
            $text = [regex]::Replace($text, '(?m)^\[FeatureSettings\]\r?\r\n', "[FeatureSettings]`n$exclude`n", 1)
        } else {
            $text = $text.TrimEnd() + "`n`n[FeatureSettings]`n$exclude`n"
        }
        [IO.File]::WriteAllText($conf, $text, (New-Object Text.UTF8Encoding($false)))
        Say '✓ 已設定不掃描隱藏資料夾（原設定備份為 Kobo eReader.conf.bak）' 'Green'
    } else {
        Say '✓ 不掃描隱藏資料夾：已設定過'
    }
} else {
    Say '! 找不到 Kobo eReader.conf，請先完成 Kobo 開機設定再安裝。' 'Red'
    exit 1
}

# 3. NickelMenu（拔掉 USB 後 Kobo 會自動安裝並重開機）
if (Test-Path (Join-Path $adds 'nm\doc')) {
    Say '✓ NickelMenu：已安裝'
} else {
    Copy-Item (Join-Path $pkg 'KoboRoot.tgz') (Join-Path $kobo '.kobo\KoboRoot.tgz') -Force
    Say '✓ NickelMenu：安裝檔已放入，拔掉 USB 後會自動安裝' 'Green'
}

# 4. KOReader（版本相同就略過）
$zipPath = Join-Path $pkg 'koreader-kobo.zip'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $revEntry = $zip.GetEntry('koreader/git-rev')
    $pkgRev = (New-Object IO.StreamReader($revEntry.Open())).ReadToEnd().Trim()
    $revFile = Join-Path $adds 'koreader\git-rev'
    $devRev = if (Test-Path $revFile) { (Get-Content $revFile -Raw).Trim() } else { '' }
    if ($devRev -eq $pkgRev) {
        Say "✓ KOReader：已是 $pkgRev"
    } else {
        Say "  安裝 KOReader $pkgRev（約 1 分鐘）..."
        $n = 0
        foreach ($e in $zip.Entries) {
            if (-not $e.FullName.StartsWith('koreader/') -or $e.FullName.EndsWith('/')) { continue }
            $dest = Join-Path $adds ($e.FullName -replace '/', '\')
            New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
            $n++
        }
        Say "✓ KOReader：已安裝 $n 個檔案" 'Green'
    }
} finally { $zip.Dispose() }

# 5. AI 翻譯外掛（保留你已填好 key 的設定檔）
$plugDst = Join-Path $adds 'koreader\plugins\assistant.koplugin'
$cfgDst = Join-Path $plugDst 'configuration.lua'
$savedCfg = $null
if ((Test-Path $cfgDst) -and -not (Select-String -Path $cfgDst -SimpleMatch 'PASTE-YOUR-GEMINI-API-KEY-HERE' -Quiet)) {
    $savedCfg = [IO.File]::ReadAllBytes($cfgDst)
}
Copy-Item (Join-Path $pkg 'assistant.koplugin') (Join-Path $adds 'koreader\plugins') -Recurse -Force
if ($savedCfg) {
    [IO.File]::WriteAllBytes($cfgDst, $savedCfg)
    $cfg = [IO.File]::ReadAllText($cfgDst)
    if ($cfg -notmatch 'show_on_main_popup' -and $cfg -match '(?m)^        prompts = \{\},') {
        $cfg = [regex]::Replace($cfg, '(?m)^        prompts = \{\},',
            "        prompts = {`n            translate = { show_on_main_popup = true },`n        },", 1)
        [IO.File]::WriteAllText($cfgDst, $cfg, (New-Object Text.UTF8Encoding($false)))
    }
    Say '✓ AI 翻譯外掛：已更新（保留你原本的 API key）' 'Green'
    $needKey = $false
} else {
    Say '✓ AI 翻譯外掛：已安裝' 'Green'
    $needKey = $true
}

# 5b. 詢問並測試 Gemini API key（key 只寫進 Kobo 上的設定檔，不會顯示或另存）
function Test-GeminiKey([string]$key) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $body = '{"contents":[{"parts":[{"text":"Reply with OK"}]}]}'
    $url = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent'
    try {
        Invoke-RestMethod $url -Method Post -Body $body -ContentType 'application/json' `
            -Headers @{ 'x-goog-api-key' = $key } -TimeoutSec 20 -UseBasicParsing | Out-Null
        return 'ok'
    } catch {
        $resp = $_.Exception.Response
        if (-not $resp) { return 'offline' }
        $code = [int]$resp.StatusCode
        if ($code -in 400, 401, 403) { return 'invalid' }
        return "busy:$code"   # 429 / 5xx：key 應該沒問題，只是暫時忙線
    }
}
# 讀出設定檔裡 gemini 的 key（只在記憶體裡比對，不顯示）
function Get-CurrentKey {
    $m = [regex]::Match([IO.File]::ReadAllText($cfgDst), '(?m)^\s*api_key\s*=\s*"([^"]*)"')
    if ($m.Success) { return $m.Groups[1].Value } else { return $null }
}
# 讓使用者貼上 key、測試、寫入；成功回傳 $true，按 Enter 略過回傳 $false
function Read-ApiKey([string]$oldValue) {
    for ($try = 1; $try -le 3; $try++) {
        $sec = Read-Host -AsSecureString 'API key'
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        try { $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        # 去掉空白、換行與前後引號（複製時常會多帶到）；key 本身的格式交給 Gemini 判斷
        $key = ($key -replace '\s', '').Trim([char[]]'"''`,;')
        $key = ($key -replace '^(?i)api_?key[:=]', '').Trim([char[]]'"''`,;')
        if ($key -eq '') { return $false }
        if ($key -notmatch '^[^"''\\]{20,300}$') {
            Say "  看起來不像 API key（長度 $($key.Length)，或含有引號、反斜線），請只複製 key 本身後重新貼上。" 'Red'; continue
        }
        Say '  測試 key 中...'
        $r = Test-GeminiKey $key
        if ($r -eq 'invalid') { Say '  Gemini 說這個 key 無效，請確認有完整複製後重新貼上。' 'Red'; continue }
        $cfg = [IO.File]::ReadAllText($cfgDst)
        $cfg = $cfg.Replace("api_key = `"$oldValue`"", "api_key = `"$key`"")
        [IO.File]::WriteAllText($cfgDst, $cfg, (New-Object Text.UTF8Encoding($false)))
        $key = $null
        switch -Wildcard ($r) {
            'ok'      { Say '✓ API key 測試成功，已寫入 Kobo' 'Green' }
            'offline' { Say '✓ API key 已寫入 Kobo（電腦連不上 Gemini，所以沒有測試）' 'Yellow' }
            'busy*'   { Say "✓ API key 已寫入 Kobo（Gemini 目前忙線 $($r.Substring(5))，稍後再試即可）" 'Yellow' }
        }
        return $true
    }
    Say '  已略過，可以之後再執行一次安裝程式。' 'Yellow'
    return $false
}

if (-not $NoKeyPrompt) {
    Say ''
    if ($needKey) {
        Say '請貼上你的 Gemini API key（在 Google AI Studio 申請）。' 'Cyan'
        Say '  在這個視窗按滑鼠右鍵即可貼上；畫面不會顯示 key。直接按 Enter 可略過、之後手動填。'
        if (Read-ApiKey 'PASTE-YOUR-GEMINI-API-KEY-HERE') { $needKey = $false }
    } else {
        $cur = Get-CurrentKey
        Say '檢查目前的 Gemini API key...'
        $r = if ($cur) { Test-GeminiKey $cur } else { 'invalid' }
        $cur2 = $cur; $cur = $null
        switch -Wildcard ($r) {
            'ok'      { Say '✓ 目前的 API key 可以正常使用' 'Green' }
            'invalid' { Say '! 目前的 API key 無效（可能已刪除或過期），建議更換。' 'Red' }
            'offline' { Say '  電腦連不上 Gemini，無法測試目前的 key。' 'Yellow' }
            'busy*'   { Say "  Gemini 目前忙線（$($r.Substring(5))），目前的 key 應該沒問題。" 'Yellow' }
        }
        Say '要更換 API key 嗎？貼上新的 key（按滑鼠右鍵），或直接按 Enter 保留原本的。' 'Cyan'
        if (-not (Read-ApiKey $cur2)) { Say '✓ 保留原本的 API key' }
        $cur2 = $null
    }
}

# 6. 精簡版介面補丁
$patchDst = Join-Path $adds 'koreader\patches'
New-Item -ItemType Directory -Force $patchDst | Out-Null
Copy-Item (Join-Path $pkg 'patches\*.lua') $patchDst -Force
Say '✓ 精簡版介面：已安裝' 'Green'

# 6b. Kobo 原本閱讀器的選字「AI 翻譯」（借用 KOReader 的連線元件）
$trDst = Join-Path $adds 'ai-translate'
New-Item -ItemType Directory -Force $trDst | Out-Null
Copy-Item (Join-Path $pkg 'ai-translate\*') $trDst -Force
Copy-Item $verFile (Join-Path $trDst 'VERSION') -Force -ErrorAction SilentlyContinue
Say "✓ 原本閱讀器的 AI 翻譯：已安裝 v$version" 'Green'

# 7. NickelMenu 設定：選字選單加「AI 翻譯」，隱藏底部按鈕
$nmDir = Join-Path $adds 'nm'
New-Item -ItemType Directory -Force $nmDir | Out-Null
Copy-Item (Join-Path $pkg 'nm\ai-reader') $nmDir -Force
foreach ($old in 'koreader', 'dashboard') {
    $p = Join-Path $nmDir $old
    if (Test-Path $p) { Remove-Item $p -Force }
}
Say '✓ 選字選單「AI 翻譯」：已設定（底部按鈕已隱藏）' 'Green'

# 完成
Say ''
Say '安裝完成！接下來：' 'Cyan'
$step = 1
if ($needKey) {
    Say "  $step. 用記事本打開 $cfgDst"
    Say '     把 PASTE-YOUR-GEMINI-API-KEY-HERE 換成你的 Gemini API key（引號保留），存檔。'
    $step++
}
Say "  $step. 在電腦上安全移除 Kobo，拔掉 USB，再重新開機一次。"; $step++
Say "  $step. 打開任何一本書，長按選取文字 →「AI 翻譯」。"
