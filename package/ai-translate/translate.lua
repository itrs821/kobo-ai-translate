-- AI 翻譯（給 Kobo 原本的閱讀器用）
-- 由 NickelMenu 選字選單呼叫：run.sh '<選取的文字>'
-- 借用 KOReader 內建的 luajit / HTTPS / JSON 元件，呼叫 Gemini 翻成繁體中文。
-- API key 直接讀 KOReader AI 外掛的 configuration.lua，不另外存一份。
-- NickelMenu 最多等 10 秒，所以整個流程控制在約 9 秒內。

local KO = "/mnt/onboard/.adds/koreader"
local HERE = "/mnt/onboard/.adds/ai-translate"
package.path = KO .. "/common/?.lua;" .. package.path
package.cpath = KO .. "/common/?.so;" .. package.cpath

local LOG = HERE .. "/last.log" -- 只記錄狀態，不記錄 key
local BUDGET = 8.5              -- 秒

-- 翻譯用的模型：先用快速的 Lite，忙線或不支援再換外掛設定的模型
local PREFERRED_MODEL = "gemini-flash-lite-latest"

local socket = require("socket")
local t0 = socket.gettime()
local function elapsed() return socket.gettime() - t0 end

local function log(s)
    local f = io.open(LOG, "a")
    if f then f:write(os.date("%m-%d %H:%M:%S "), string.format("[%.1fs] ", elapsed()), s, "\n"); f:close() end
end

-- NickelMenu 的對話框不會自動換行，所以自己換行。
-- 寬度單位：英數字 1 格、中文等全形字 2 格；Forma 一行約可放 72 格，留點餘裕。
local WRAP = 62
local function wrap_line(line)
    local out, cur, curw = {}, {}, 0
    local last_space -- cur 裡最後一個空白的位置（英文盡量在空白處斷行）
    for ch in line:gmatch("[^\128-\191][\128-\191]*") do
        local w = (#ch == 1) and 1 or 2
        if curw + w > WRAP and #cur > 0 then
            if ch ~= " " and last_space and last_space > 1 then
                local head = table.concat(cur, "", 1, last_space - 1)
                local tail = {}
                for i = last_space + 1, #cur do tail[#tail + 1] = cur[i] end
                out[#out + 1] = head
                cur, curw = tail, 0
                for _, c in ipairs(cur) do curw = curw + ((#c == 1) and 1 or 2) end
            else
                out[#out + 1] = table.concat(cur)
                cur, curw = {}, 0
            end
            last_space = nil
            for i, c in ipairs(cur) do if c == " " then last_space = i end end
            if ch == " " and #cur == 0 then goto continue end
        end
        cur[#cur + 1] = ch
        curw = curw + w
        if ch == " " then last_space = #cur end
        ::continue::
    end
    out[#out + 1] = table.concat(cur)
    return table.concat(out, "\n")
end
local function wrap(s)
    local lines = {}
    for line in (s .. "\n"):gmatch("(.-)\r?\n") do lines[#lines + 1] = wrap_line(line) end
    return table.concat(lines, "\n")
end

local function finish(msg)
    io.write(wrap(msg), "\n")
    log("done: " .. msg:sub(1, 160):gsub("\n", " "))
    os.exit(0) -- 一律回傳成功，NickelMenu 才會把訊息顯示出來
end

-- 依 UTF-8 字元邊界截斷，避免切到半個中文字
local function utf8cut(s, n)
    if #s <= n then return s end
    local i = n
    while i > 0 do
        local b = s:byte(i + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return s:sub(1, i)
end

-- 1. 選取的文字
local text = (arg[1] or ""):gsub("^%s+", ""):gsub("%s+$", "")
if text == "" then finish("沒有選取到文字。") end
text = utf8cut(text, 4000)

-- 2. 讀 Gemini 設定
local ok, conf = pcall(dofile, KO .. "/plugins/assistant.koplugin/configuration.lua")
local g = ok and type(conf) == "table" and conf.provider_settings and conf.provider_settings.gemini
if type(g) ~= "table" or type(g.api_key) ~= "string" or g.api_key == ""
        or g.api_key:find("PASTE%-YOUR") then
    finish("還沒設定 Gemini API key。\n請在 .adds/koreader/plugins/assistant.koplugin/configuration.lua 填入 key。")
end
local base = g.base_url or "https://generativelanguage.googleapis.com/v1beta/models/"
if base:sub(-1) ~= "/" then base = base .. "/" end
local host = base:match("^https://([^/:]+)") or "generativelanguage.googleapis.com"

local models = { PREFERRED_MODEL }
if g.model and g.model ~= PREFERRED_MODEL then table.insert(models, g.model) end

-- 3. 等網路（NickelMenu 已先叫 Kobo 連 Wi-Fi，這裡最多等 5 秒）
local function online()
    local addr = socket.dns.toip(host)
    return addr ~= nil
end
if not online() then
    log("waiting for network")
    while not online() do
        if elapsed() > 5 then
            finish("目前沒有網路。\n請確認 Kobo 已連上 Wi-Fi，再點一次「AI 翻譯」。")
        end
        socket.sleep(0.5)
    end
    log("network up")
end

local https = require("ssl.https")
local ltn12 = require("ltn12")
local json = require("dkjson")

local prompt = "你是專業的文學與口語翻譯助手。請把下面的原文翻譯成自然流暢的繁體中文（台灣用語）。\n"
    .. "格式要求：\n"
    .. "1. 先直接給出譯文。\n"
    .. "2. 若原文有俚語、慣用語、雙關或微妙的語氣，空一行後用「註：」開頭，以 1～2 句簡短說明；沒有就省略。\n"
    .. "3. 純文字輸出，不要用 Markdown 符號（如 ** 或 #），不要加開場白、標題或引號。\n\n"
    .. "原文：\n" .. text

-- 對話框上方顯示的原文（太長就截斷）
-- 原文只顯示前 2 行，其餘用「…」代替，把空間留給譯文
local function preview(s)
    s = "「" .. s:gsub("%s+", " ") .. "」"
    local lines = {}
    for l in (wrap_line(s) .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
    if #lines <= 2 then return table.concat(lines, "\n") end
    return lines[1] .. "\n" .. utf8cut(lines[2], #lines[2] - 6) .. "…」"
end
local function show(result)
    finish(preview(text) .. "\n────────\n" .. result)
end

local function call(model, thinking_off)
    local remaining = BUDGET - elapsed()
    if remaining < 1.5 then return nil, "no time" end
    https.TIMEOUT = remaining
    local body = { contents = { { parts = { { text = prompt } } } } }
    if thinking_off then
        body.generationConfig = { thinkingConfig = { thinkingBudget = 0 } } -- 不思考，回得比較快
    end
    local data = json.encode(body)
    local out = {}
    log("request " .. model .. (thinking_off and " (no thinking)" or ""))
    local r, code = https.request{
        url = base .. model .. ":generateContent",
        method = "POST",
        headers = {
            ["Content-Type"] = "application/json",
            ["Content-Length"] = tostring(#data),
            ["x-goog-api-key"] = g.api_key,
        },
        source = ltn12.source.string(data),
        sink = ltn12.sink.table(out),
        verify = "peer",
        cafile = KO .. "/data/ca-bundle.crt",
    }
    log("response " .. tostring(code))
    return r, code, table.concat(out)
end

local function errmsg(resp)
    local obj = json.decode(resp or "")
    return type(obj) == "table" and type(obj.error) == "table" and obj.error.message or (resp or ""):sub(1, 200)
end

-- 4. 依序嘗試模型
-- 有些模型不接受「不思考」參數（回 400 Invalid argument），記在這個檔案，下次直接不加
local function plain_flag(model) return HERE .. "/plain-" .. model:gsub("[^%w%.%-]", "_") end
local function is_plain(model)
    local f = io.open(plain_flag(model), "r")
    if f then f:close(); return true end
    return false
end

local last_problem
for _, model in ipairs(models) do
    local want_nothink = not is_plain(model)
    local r, code, resp = call(model, want_nothink)
    if r and code == 400 and want_nothink
            and not tostring(errmsg(resp)):lower():find("api key") then
        log("400 with thinkingConfig: " .. tostring(errmsg(resp)):sub(1, 120) .. " -> retry plain")
        r, code, resp = call(model, false)
        if r and code == 200 then
            local f = io.open(plain_flag(model), "w")
            if f then f:write("thinkingConfig rejected\n"); f:close() end
        end
    end

    if not r then
        local err = tostring(code)
        if err:find("certificate") then
            finish("連線憑證驗證失敗，請確認 Kobo 的日期時間正確。")
        end
        -- wantread / timeout / no time：Gemini 太慢
        last_problem = "slow"
        break
    elseif code == 200 then
        local obj = json.decode(resp)
        local parts = {}
        local cand = type(obj) == "table" and obj.candidates and obj.candidates[1]
        if cand and cand.content and cand.content.parts then
            for _, p in ipairs(cand.content.parts) do
                if type(p.text) == "string" and not p.thought then table.insert(parts, p.text) end
            end
        end
        local result = table.concat(parts):gsub("^%s+", ""):gsub("%s+$", "")
        result = result:gsub("%*%*", ""):gsub("\n%s*#+%s*", "\n") -- 萬一模型還是用了 Markdown
        if result ~= "" then show(result) end
        finish("Gemini 沒有回傳譯文" .. (cand and cand.finishReason and ("（" .. cand.finishReason .. "）") or "") .. "。")
    elseif code == 400 and tostring(errmsg(resp)):lower():find("api key") then
        finish("Gemini API key 無效，請檢查 configuration.lua 裡的 key。")
    elseif code == 404 or code == 429 or code == 500 or code == 503 then
        -- 模型不存在、額度用完或忙線：換下一個模型
        last_problem = code .. ": " .. tostring(errmsg(resp))
    else
        finish("Gemini 回傳錯誤（" .. tostring(code) .. "）：\n" .. tostring(errmsg(resp)))
    end
end

if last_problem == "slow" then
    finish("Gemini 回應太慢（可能目前使用的人太多），請稍後再點一次。")
elseif last_problem and last_problem:find("^429") then
    finish("Gemini 免費額度暫時用完了，請稍後再試。")
else
    finish("Gemini 目前忙線中，請稍後再點一次。\n（" .. tostring(last_problem) .. "）")
end
